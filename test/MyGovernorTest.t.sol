// SPDX-License-Identifier: MIT

pragma solidity ^0.8.1;

import {Test} from "forge-std/Test.sol";
import {MyGovernor} from "../src/MyGovernor.sol";
import {Box} from "../src/Box.sol";
import {TimeLock} from "../src/TimeLock.sol";
import {GovToken} from "../src/GovToken.sol";
import {console} from "forge-std/console.sol";

contract MyGovernorTest is Test{

    MyGovernor governor;
    Box box;
    TimeLock timelock;
    GovToken govToken;

    address public USER = makeAddr("user");
    uint256 public constant INITIAL_SUPPLY = 100 ether;

    address[] proposers;
    address[] executors;

    uint256[] values;
    bytes[] calldatas;
    address[] targets;

    uint256 public constant MIN_DELAY = 3600; // 1 hour - after a vote passes
    uint256 public constant VOTING_DELAY = 1; // how many blocks till a vote is active
    uint256 public constant VOTING_PERIOD = 50400; // This is how long voting lasts
    uint256 public constant QUORUM_PERCENTAGE = 4; // Need 4% of voters to pass


    function setUp() public{
        govToken = new GovToken();
        govToken.mint(USER, INITIAL_SUPPLY);

        vm.startPrank(USER);
        govToken.delegate(USER);
        timelock = new TimeLock(MIN_DELAY, proposers, executors);
        governor = new MyGovernor(govToken, timelock);

        bytes32 proposerRole = timelock.PROPOSER_ROLE();
        bytes32 executorRole = timelock.EXECUTOR_ROLE();
        bytes32 adminRole = timelock.DEFAULT_ADMIN_ROLE();

        timelock.grantRole(proposerRole, address(governor));
        timelock.grantRole(executorRole, address(0));
        timelock.grantRole(adminRole, USER);
        
        
        box = new Box(USER);
        box.transferOwnership(address(timelock));
        vm.stopPrank();
    }

    function test_CantUpdateBoxWithoutGovernance() public{
        vm.expectRevert();
        box.store(1);
    }

    function test_GovernanceUpdatesBox() public {
        uint256 valueToStore = 888;
        string memory description = "Store 1 in Box";
        bytes memory encodedFunctionCall = abi.encodeWithSignature("store(uint256)", valueToStore);
        values.push(0);

        calldatas.push(encodedFunctionCall);
        targets.push(address(box));

        // 1. Propose to the DAO
        uint256 proposalId = governor.propose(targets, values, calldatas, description);
        bytes32 descriptionHash = keccak256(abi.encodePacked(description)); // Calculate hash here

        // View the state
        console.log("Proposal State: ", uint256(governor.state(proposalId)));

        // Move the chain past VOTING_DELAY to the Active state
        // Use the Governor's own delay constant
        vm.roll(block.number + governor.votingDelay() + 1);

        console.log("Proposal State: ", uint256(governor.state(proposalId)));

        // 2. Vote
        string memory reason = "cuz blue frog is cool";
        uint8 voteWav = 1; // voting yes

        vm.prank(USER);
        governor.castVoteWithReason(proposalId, voteWav , reason);

        // vm.warp(block.timestamp + VOTING_PERIOD + 1);
        vm.roll(block.number + VOTING_PERIOD +1);

        // 3. Queue the TX
        // Ensure all parameters match the original proposal
        governor.queue(targets, values, calldatas, descriptionHash );

        // Move the chain past MIN_DELAY (Timelock delay)
        vm.warp(block.timestamp + MIN_DELAY + 1);
        
        // 4. Execute
        governor.execute(targets, values, calldatas, descriptionHash);
        
        // 5. Assert
        assert(box.getNumber() == valueToStore);
        console.log("Box value: ", box.getNumber());

    }
}