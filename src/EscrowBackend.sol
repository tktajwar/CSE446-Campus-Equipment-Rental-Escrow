// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.20;

contract EscrowBackend {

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

mapping(address => User) public users;

event UserRegistered(address indexed user, string name, string ipfsAvatarCID);

error CoordinatorCannotRegister();
error AlreadyRegistered();

function register(string calldata name, string calldata ipfsAvatarCID) external {
    if (msg.sender == coordinator) revert CoordinatorCannotRegister();
    if (users[msg.sender].registered) revert AlreadyRegistered();

    users[msg.sender] = User({
        registered: true,
        name: name,
        ipfsAvatarCID: ipfsAvatarCID
    });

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
    uint256 indexed listingId,
    address indexed owner,
    uint256 rentalFee,
    uint256 deposit,
    string ipfsDetailsCID
);

error NotRegistered();
error InvalidFee();
error InvalidDeposit();

function createListing(
    uint256 rentalFee,
    uint256 deposit,
    string calldata ipfsDetailsCID
) external returns (uint256 listingId) {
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
    Disputed,
    Released,
    Cancelled,
    Expired,
    Resolved
}

struct Booking {
    uint256 listingId;
    address borrower;
    uint256 pickupDeadline;
    uint256 returnDeadline;
    BookingStatus status;
    string ipfsReturnCID;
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

function bookEquipment(
    uint256 listingId,
    uint256 pickupDeadline,
    uint256 returnDeadline
) external payable returns (uint256 bookingId) {
    if (!users[msg.sender].registered) revert NotRegistered();

    Listing storage listing = listings[listingId];
    if (listing.status != ListingStatus.Available) revert ListingNotAvailable();
    if (listing.owner == msg.sender) revert OwnerCannotBook();
    if (pickupDeadline <= block.timestamp) revert InvalidPickupDeadline();
    if (returnDeadline <= pickupDeadline) revert InvalidReturnDeadline();
    if (msg.value != listing.rentalFee + listing.deposit) revert IncorrectPayment();

    listing.status = ListingStatus.Booked;

    bookingId = nextBookingId++;
    bookings[bookingId] = Booking({
    listingId: listingId,
    borrower: msg.sender,
    pickupDeadline: pickupDeadline,
    returnDeadline: returnDeadline,
    status: BookingStatus.Booked,
    ipfsReturnCID: ""
});

    emit EquipmentBooked(bookingId, listingId, msg.sender, pickupDeadline, returnDeadline);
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


}