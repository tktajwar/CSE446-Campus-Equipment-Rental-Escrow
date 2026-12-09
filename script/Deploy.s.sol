// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {Script} from "forge-std/Script.sol";
import {EscrowBackend} from "../src/EscrowBackend.sol";

contract DeployEscrow is Script {
    function run() external returns (EscrowBackend escrow) {
        vm.startBroadcast();
        escrow = new EscrowBackend();
        vm.stopBroadcast();
    }
}
