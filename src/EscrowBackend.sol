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

}