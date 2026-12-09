#!/usr/bin/env bash
# test/e2e_escrow.sh
# Manual end-to-end checks for EscrowBackend on a local Anvil node.
set -euo pipefail

RPC="${RPC:-http://127.0.0.1:8545}"
CONTRACT="${CONTRACT:-0xe7f1725E7734CE288F8367e1Bb143E90bb3F0512}"

COORD_KEY="0xac0974bec39a17e36ba4a6b4d238ff944bacb478cbed5efcae784d7bf4f2ff80"
OWNER_KEY="0x59c6995e998f97a5a0044966f0945389dc9e86dae88c7a8412f4603b6b78690d"
BORROWER_KEY="0x5de4111afa1a4b94908f83103eb1f1706367c2e68ca870fc3fb9a804cdab365a"

STRANGER_KEY="0x7c852118294e51e653712a81e05800f419141751be58f605c371e15141b007a6"

COORD_ADDR=$(cast wallet address --private-key "$COORD_KEY")
OWNER_ADDR=$(cast wallet address --private-key "$OWNER_KEY")
BORROWER_ADDR=$(cast wallet address --private-key "$BORROWER_KEY")

RENTAL_FEE=1000000000000000   
DEPOSIT=2000000000000000      
TOTAL=$((RENTAL_FEE + DEPOSIT))
FEE=$((RENTAL_FEE * 200 / 10000))  


LISTING_AVAILABLE=0
LISTING_BOOKED=1
LISTING_RETIRED=2
BOOKING_BOOKED=0
BOOKING_INUSE=1
BOOKING_RETURN_REPORTED=2
BOOKING_RELEASED=3
BOOKING_CANCELLED=4
BOOKING_EXPIRED=5

PASS=0
FAIL=0



ok()   { PASS=$((PASS + 1)); echo "  PASS: $1"; }
bad()  { FAIL=$((FAIL + 1)); echo "  FAIL: $1"; }

section() { echo; echo "== $1 =="; }


send_ok() {
  local key="$1"; shift
  cast send "$CONTRACT" "$@" --private-key "$key" --rpc-url "$RPC" >/dev/null
}


expect_revert() {
  local label="$1"; local key="$2"; shift 2
  if cast send "$CONTRACT" "$@" --private-key "$key" --rpc-url "$RPC" >/dev/null 2>&1; then
    bad "$label (expected revert, tx succeeded)"
  else
    ok "$label reverted"
  fi
}


call() { cast call "$CONTRACT" "$@" --rpc-url "$RPC"; }

assert_eq() {
  local label="$1" expected="$2" actual="$3"
  if [[ "$expected" == "$actual" ]]; then
    ok "$label ($actual)"
  else
    bad "$label (expected $expected, got $actual)"
  fi
}

now() { cast block latest --rpc-url "$RPC" -f timestamp; }

advance_time() {
  cast rpc evm_increaseTime "$1" --rpc-url "$RPC" >/dev/null
  cast rpc evm_mine --rpc-url "$RPC" >/dev/null
}

balance_of() { call "withdrawableBalances(address)(uint256)" "$1"; }


new_listing() {
  local id
  id=$(call "nextListingId()(uint256)")
  send_ok "$OWNER_KEY" "listEquipment(uint256,uint256,string)" \
    "$RENTAL_FEE" "$DEPOSIT" "ipfs://QmTestDetails" >/dev/null
  echo "$id"
}


new_booking() {
  local listing_id="$1" pickup_offset="$2" return_offset="$3"
  local t pickup ret bid
  t=$(now)
  pickup=$((t + pickup_offset))
  ret=$((t + return_offset))
  bid=$(call "nextBookingId()(uint256)")
  send_ok "$BORROWER_KEY" "bookEquipment(uint256,uint256,uint256)" \
    "$listing_id" "$pickup" "$ret" --value "$TOTAL"
  echo "$bid"
}



section "Setup: registration"

cast send "$CONTRACT" "register(string,string)" "Owner" "ipfs://QmOwnerAvatar" \
  --private-key "$OWNER_KEY" --rpc-url "$RPC" >/dev/null 2>&1 || true
cast send "$CONTRACT" "register(string,string)" "Borrower" "ipfs://QmBorrowerAvatar" \
  --private-key "$BORROWER_KEY" --rpc-url "$RPC" >/dev/null 2>&1 || true

expect_revert "Coordinator cannot register" "$COORD_KEY" \
  "register(string,string)" "Coordinator" "ipfs://QmX"



section "1. Booking payment checks"
L1=$(new_listing)
T=$(now)

expect_revert "Booking with msg.value one Wei too low" "$BORROWER_KEY" \
  "bookEquipment(uint256,uint256,uint256)" "$L1" $((T+100)) $((T+1000)) --value $((TOTAL - 1))
expect_revert "Booking with msg.value one Wei too high" "$BORROWER_KEY" \
  "bookEquipment(uint256,uint256,uint256)" "$L1" $((T+100)) $((T+1000)) --value $((TOTAL + 1))
expect_revert "Owner booking own listing" "$OWNER_KEY" \
  "bookEquipment(uint256,uint256,uint256)" "$L1" $((T+100)) $((T+1000)) --value "$TOTAL"
expect_revert "Unregistered user booking" "$STRANGER_KEY" \
  "bookEquipment(uint256,uint256,uint256)" "$L1" $((T+100)) $((T+1000)) --value "$TOTAL"
expect_revert "returnDeadline not after pickupDeadline" "$BORROWER_KEY" \
  "bookEquipment(uint256,uint256,uint256)" "$L1" $((T+500)) $((T+500)) --value "$TOTAL"



section "2. State transitions (happy path)"
L2=$(new_listing)
B2=$(new_booking "$L2" 300 3000)
assert_eq "Listing is Booked" "$LISTING_BOOKED" "$(call "listingStatus(uint256)(uint8)" "$L2")"
assert_eq "Booking is Booked" "$BOOKING_BOOKED" "$(call "bookingStatus(uint256)(uint8)" "$B2")"

expect_revert "Return submitted before pickup" "$BORROWER_KEY" \
  "submitReturn(uint256,string)" "$B2" "ipfs://QmReturn"
expect_revert "Owner cannot confirm pickup" "$OWNER_KEY" "confirmPickup(uint256)" "$B2"

send_ok "$BORROWER_KEY" "confirmPickup(uint256)" "$B2"
assert_eq "Booking is InUse" "$BOOKING_INUSE" "$(call "bookingStatus(uint256)(uint8)" "$B2")"

expect_revert "Owner cannot approve while InUse" "$OWNER_KEY" "approveReturn(uint256)" "$B2"

send_ok "$BORROWER_KEY" "submitReturn(uint256,string)" "$B2" "ipfs://QmReturn"
assert_eq "Booking is ReturnReported" "$BOOKING_RETURN_REPORTED" "$(call "bookingStatus(uint256)(uint8)" "$B2")"

expect_revert "Borrower cannot approve own return" "$BORROWER_KEY" "approveReturn(uint256)" "$B2"

OWNER_BEFORE=$(balance_of "$OWNER_ADDR")
send_ok "$OWNER_KEY" "approveReturn(uint256)" "$B2"
assert_eq "Booking is Released" "$BOOKING_RELEASED" "$(call "bookingStatus(uint256)(uint8)" "$B2")"



section "3. Settlement"
OWNER_AFTER=$(balance_of "$OWNER_ADDR")
assert_eq "Owner credited rentalFee minus 2% fee" \
  "$((RENTAL_FEE - FEE))" "$((OWNER_AFTER - OWNER_BEFORE))"

expect_revert "claimFunds with nothing to claim" "$STRANGER_KEY" "claimFunds()"

OWNER_ETH_BEFORE=$(cast balance "$OWNER_ADDR" --rpc-url "$RPC")
send_ok "$OWNER_KEY" "claimFunds()"
assert_eq "Owner withdrawable reset to zero" "0" "$(balance_of "$OWNER_ADDR")"



section "4. Cancellation"
L4=$(new_listing)
B4=$(new_booking "$L4" 300 3000)
BORROWER_BEFORE=$(balance_of "$BORROWER_ADDR")
send_ok "$BORROWER_KEY" "cancelBooking(uint256)" "$B4"
assert_eq "Booking is Cancelled" "$BOOKING_CANCELLED" "$(call "bookingStatus(uint256)(uint8)" "$B4")"
assert_eq "Borrower refunded full amount" "$TOTAL" \
  "$(( $(balance_of "$BORROWER_ADDR") - BORROWER_BEFORE ))"



section "5. Expiry after pickupDeadline"
L5=$(new_listing)
B5=$(new_booking "$L5" 100 3000)
advance_time 200
expect_revert "Cancel after pickupDeadline" "$BORROWER_KEY" "cancelBooking(uint256)" "$B5"
send_ok "$OWNER_KEY" "expireBooking(uint256)" "$B5"
assert_eq "Booking is Expired" "$BOOKING_EXPIRED" "$(call "bookingStatus(uint256)(uint8)" "$B5")"



section "6. Post-return dispute"
L6=$(new_listing)
B6=$(new_booking "$L6" 100 5000)
send_ok "$BORROWER_KEY" "confirmPickup(uint256)" "$B6"
send_ok "$BORROWER_KEY" "submitReturn(uint256,string)" "$B6" "ipfs://QmReturn6"

send_ok "$OWNER_KEY" "openDispute(uint256,string)" "$B6" "ipfs://QmEvidence6"
expect_revert "Non-Coordinator cannot resolve" "$OWNER_KEY" \
  "resolveDispute(uint256,uint256)" "$B6" 0
expect_revert "Award above deposit reverts" "$COORD_KEY" \
  "resolveDispute(uint256,uint256)" "$B6" $((DEPOSIT + 1))

OWNER_PRE=$(balance_of "$OWNER_ADDR")
BORROWER_PRE=$(balance_of "$BORROWER_ADDR")
AWARD=$((DEPOSIT / 2))
send_ok "$COORD_KEY" "resolveDispute(uint256,uint256)" "$B6" "$AWARD"
assert_eq "Owner receives net fee plus deposit award" "$((RENTAL_FEE - FEE + AWARD))" "$(( $(balance_of "$OWNER_ADDR") - OWNER_PRE ))"
assert_eq "Borrower receives deposit remainder" "$((DEPOSIT - AWARD))" \
  "$(( $(balance_of "$BORROWER_ADDR") - BORROWER_PRE ))"



section "7. Non-return dispute"
L7=$(new_listing)
B7=$(new_booking "$L7" 100 500)
send_ok "$BORROWER_KEY" "confirmPickup(uint256)" "$B7"
expect_revert "Dispute before returnDeadline" "$OWNER_KEY" \
  "openDispute(uint256,string)" "$B7" "ipfs://QmEvidence7"

advance_time 1000
OWNER_PRE=$(balance_of "$OWNER_ADDR")
send_ok "$OWNER_KEY" "openDispute(uint256,string)" "$B7" "ipfs://QmEvidence7"
assert_eq "Owner receives full deposit" "$DEPOSIT" "$(( $(balance_of "$OWNER_ADDR") - OWNER_PRE ))"
assert_eq "Listing is Retired" "$LISTING_RETIRED" "$(call "listingStatus(uint256)(uint8)" "$L7")"



echo
echo "Passed: $PASS   Failed: $FAIL"
[[ "$FAIL" -eq 0 ]]
