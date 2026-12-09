// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.20;

contract EscrowBackend {
    uint256 public constant PLATFORM_FEE_BPS = 200; // i.e. 0.02
    uint256 public constant BPS_DENOMINATOR = 10_000;

    enum ListingStatus {
        Available,
        Booked,
        Unavailable,
        Retired
    }

    address public immutable coordinator;

    constructor() {
        coordinator = msg.sender;
    }

    struct User {
        bool registered;
        string name;
        string ipfsAvatarCID;
    }

    mapping(address => uint256) public withdrawableBalances;

    event BookingCancelled(uint256 indexed bookingId);
    event BookingExpired(uint256 indexed bookingId, address indexed by);
    event ReturnApproved(uint256 indexed bookingId);
    event DisputeOpened(uint256 indexed bookingId, address indexed opener, string ipfsEvidenceCID);
    event DisputeResolved(uint256 indexed bookingId, uint256 ownerDepositAward);
    event FundsWithdrawn(address indexed user, uint256 amount);

    error NotOwner();
    error NotCoordinator();
    error InvalidStatus();
    error NotDisputeParty();
    error PickupDeadlinePassed();
    error PickupDeadlineNotPassed();
    error DisputeWindowNotOpen();
    error AwardExceedsDeposit();
    error NonReturnAwardMustBeFullDeposit();
    error NothingToClaim();
    error TransferFailed();

    mapping(address => User) public users;

    event UserRegistered(address indexed user, string name, string ipfsAvatarCID);

    error CoordinatorCannotRegister();
    error AlreadyRegistered();

    function register(string calldata name, string calldata ipfsAvatarCID) external {
        if (msg.sender == coordinator) revert CoordinatorCannotRegister();
        if (users[msg.sender].registered) revert AlreadyRegistered();

        users[msg.sender] = User({registered: true, name: name, ipfsAvatarCID: ipfsAvatarCID});

        emit UserRegistered(msg.sender, name, ipfsAvatarCID);
    }

    struct Listing {
        address owner;
        uint256 rentalFee;
        uint256 deposit;
        string ipfsDetailsCID;
        ListingStatus status;
    }

    uint256 public nextListingId;
    mapping(uint256 => Listing) public listings;

    event ListingCreated(
        uint256 indexed listingId, address indexed owner, uint256 rentalFee, uint256 deposit, string ipfsDetailsCID
    );

    error NotRegistered();
    error InvalidFee();
    error InvalidDeposit();

    function createListing(uint256 rentalFee, uint256 deposit, string calldata ipfsDetailsCID)
        external
        returns (uint256 listingId)
    {
        if (!users[msg.sender].registered) revert NotRegistered();
        if (rentalFee == 0) revert InvalidFee();
        if (deposit == 0) revert InvalidDeposit();

        listingId = nextListingId++;
        listings[listingId] = Listing({
            owner: msg.sender,
            rentalFee: rentalFee,
            deposit: deposit,
            ipfsDetailsCID: ipfsDetailsCID,
            status: ListingStatus.Available
        });

        emit ListingCreated(listingId, msg.sender, rentalFee, deposit, ipfsDetailsCID);
    }

    enum BookingStatus {
        Booked,
        InUse,
        ReturnReported,
        Released,
        Cancelled,
        Expired,
        Disputed,
        NonReturnDisputed,
        Resolved
    }

    struct Booking {
        uint256 listingId;
        address borrower;
        address owner;
        uint256 rentalFee;
        uint256 deposit;
        uint256 pickupDeadline;
        uint256 returnDeadline;
        uint256 paidAmount;
        BookingStatus status;
        string ipfsReturnCID;
        string ipfsEvidenceCID;
        uint256 ownerDepositAward;
    }

    uint256 public nextBookingId;
    mapping(uint256 => Booking) public bookings;

    event EquipmentBooked(
        uint256 indexed bookingId,
        uint256 indexed listingId,
        address indexed borrower,
        uint256 pickupDeadline,
        uint256 returnDeadline
    );

    error ListingNotAvailable();
    error OwnerCannotBook();
    error InvalidPickupDeadline();
    error InvalidReturnDeadline();
    error IncorrectPayment();

    function bookEquipment(uint256 listingId, uint256 pickupDeadline, uint256 returnDeadline)
        external
        payable
        returns (uint256 bookingId)
    {
        if (!users[msg.sender].registered) revert NotRegistered();

        Listing storage l = listings[listingId];
        require(msg.sender != l.owner, "Owner cannot book own listing");
        require(l.status == ListingStatus.Available, "Listing not available");
        require(pickupDeadline > block.timestamp, "Pickup deadline must be in the future");
        require(returnDeadline > pickupDeadline, "Return deadline must be after pickup");
        require(msg.value == l.rentalFee + l.deposit, "Incorrect payment");

        bookingId = nextBookingId++;
        bookings[bookingId] = Booking({
            listingId: listingId,
            borrower: msg.sender,
            owner: l.owner,
            rentalFee: l.rentalFee,
            deposit: l.deposit,
            pickupDeadline: pickupDeadline,
            returnDeadline: returnDeadline,
            paidAmount: msg.value,
            status: BookingStatus.Booked,
            ipfsReturnCID: "",
            ipfsEvidenceCID: "",
            ownerDepositAward: 0
        });
        emit EquipmentBooked(bookingId, listingId, msg.sender, pickupDeadline, returnDeadline);
        l.status = ListingStatus.Unavailable;
    }
    error NotBorrower();
    error InvalidBookingStatus();
    error PickupWindowClosed();

    event PickupConfirmed(uint256 indexed bookingId);

    function confirmPickup(uint256 bookingId) external {
        Booking storage booking = bookings[bookingId];
        if (booking.borrower != msg.sender) revert NotBorrower();
        if (booking.status != BookingStatus.Booked) revert InvalidBookingStatus();
        if (block.timestamp >= booking.pickupDeadline) revert PickupWindowClosed();

        booking.status = BookingStatus.InUse;

        emit PickupConfirmed(bookingId);
    }

    event ReturnReported(uint256 indexed bookingId, string ipfsReturnCID);

    function reportReturn(uint256 bookingId, string calldata ipfsReturnCID) external {
        Booking storage booking = bookings[bookingId];
        if (booking.borrower != msg.sender) revert NotBorrower();
        if (booking.status != BookingStatus.InUse) revert InvalidBookingStatus();

        booking.ipfsReturnCID = ipfsReturnCID;
        booking.status = BookingStatus.ReturnReported;

        emit ReturnReported(bookingId, ipfsReturnCID);
    }

    function cancelBooking(uint256 bookingId) external {
        Booking storage b = bookings[bookingId];
        if (msg.sender != b.borrower) revert NotBorrower();
        if (b.status != BookingStatus.Booked) revert InvalidStatus();
        if (block.timestamp >= b.pickupDeadline) revert PickupDeadlinePassed();

        b.status = BookingStatus.Cancelled;
        listings[b.listingId].status = ListingStatus.Available;
        withdrawableBalances[b.borrower] += b.rentalFee + b.deposit;
        emit BookingCancelled(bookingId);
    }

    function expireBooking(uint256 bookingId) external {
        Booking storage b = bookings[bookingId];
        if (msg.sender != b.borrower && msg.sender != b.owner) revert NotDisputeParty();
        if (b.status != BookingStatus.Booked) revert InvalidStatus();
        if (block.timestamp < b.pickupDeadline) revert PickupDeadlineNotPassed();

        b.status = BookingStatus.Expired;
        listings[b.listingId].status = ListingStatus.Available;
        withdrawableBalances[b.borrower] += b.rentalFee + b.deposit;
        emit BookingExpired(bookingId, msg.sender);
    }

    function approveReturn(uint256 bookingId) external {
        Booking storage b = bookings[bookingId];
        if (msg.sender != b.owner) revert NotOwner();
        if (b.status != BookingStatus.ReturnReported) revert InvalidStatus();

        uint256 platformFee = (b.rentalFee * PLATFORM_FEE_BPS) / 10_000;
        withdrawableBalances[coordinator] += platformFee;
        withdrawableBalances[b.owner] += b.rentalFee - platformFee;
        withdrawableBalances[b.borrower] += b.deposit;

        b.status = BookingStatus.Released;
        listings[b.listingId].status = ListingStatus.Available;
        emit ReturnApproved(bookingId);
    }

    function openDispute(uint256 bookingId, string calldata ipfsEvidenceCID) external {
        Booking storage b = bookings[bookingId];

        if (b.status == BookingStatus.ReturnReported) {
            // Post-return dispute: either party
            if (msg.sender != b.owner && msg.sender != b.borrower) revert NotDisputeParty();
            b.status = BookingStatus.Disputed;
        } else if (b.status == BookingStatus.InUse) {
            // Non-return dispute: owner only, after the return deadline
            if (msg.sender != b.owner) revert NotOwner();
            if (block.timestamp <= b.returnDeadline) revert DisputeWindowNotOpen();
            b.status = BookingStatus.NonReturnDisputed;
        } else {
            revert InvalidStatus();
        }

        b.status = BookingStatus.Disputed;
        b.ipfsEvidenceCID = ipfsEvidenceCID;
        emit DisputeOpened(bookingId, msg.sender, ipfsEvidenceCID);
    }

    function resolveDispute(uint256 bookingId, uint256 ownerDepositAward) external {
        if (msg.sender != coordinator) revert NotCoordinator();
        Booking storage b = bookings[bookingId];
        bool isNonReturn = b.status == BookingStatus.NonReturnDisputed;
        if (b.status != BookingStatus.Disputed) revert InvalidStatus();
        if (ownerDepositAward > b.deposit) revert AwardExceedsDeposit();
        if (isNonReturn && ownerDepositAward != b.deposit) revert NonReturnAwardMustBeFullDeposit();

        uint256 platformFee = (b.rentalFee * PLATFORM_FEE_BPS) / 10_000;
        withdrawableBalances[coordinator] += platformFee;
        withdrawableBalances[b.owner] += (b.rentalFee - platformFee) + ownerDepositAward;
        withdrawableBalances[b.borrower] += b.deposit - ownerDepositAward;

        b.status = BookingStatus.Resolved;
        // Non-return: listing retired (per the decisions list). Post-return: back to Available.
        listings[b.listingId].status = isNonReturn ? ListingStatus.Retired : ListingStatus.Available;
        emit DisputeResolved(bookingId, ownerDepositAward);
    }

    function claimFunds() external {
        uint256 amount = withdrawableBalances[msg.sender];
        if (amount == 0) revert NothingToClaim();

        // Zero the balance before sending ETH (checks-effects-interactions)
        withdrawableBalances[msg.sender] = 0;
        (bool ok,) = payable(msg.sender).call{value: amount}("");
        if (!ok) revert TransferFailed();
        emit FundsWithdrawn(msg.sender, amount);
    }
}
