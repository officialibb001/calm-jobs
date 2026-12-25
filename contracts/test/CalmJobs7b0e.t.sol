// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test, Actor} from "@goodbuild/Test.sol";
import {ERC20} from "@openzeppelin/contracts/token/ERC20/ERC20.sol";

interface PaymentObserver { function onFixturePayment() external; }

contract CallbackDollar is ERC20 {
    PaymentObserver private observer;
    uint256 public callbacks;

    constructor() ERC20("Test Dollar", "TEST") {}
    function mint(address to, uint256 amount) external { _mint(to, amount); }
    function observe(PaymentObserver next) external { observer = next; }

    function _update(address from, address to, uint256 amount) internal override {
        super._update(from, to, amount);
        PaymentObserver next = observer;
        if (address(next) != address(0)) {
            delete observer;
            ++callbacks;
            next.onFixturePayment();
        }
    }
}

import {CalmJobs7b0e} from "../CalmJobs7b0e.sol";

contract CalmJobs7b0eTest is Test, PaymentObserver {
    CallbackDollar private gd;
    CalmJobs7b0e private app;
    Actor private guest;
    Actor private another;
    bool private nestedBlocked;

    function setUp() public {
        gd = new CallbackDollar();
        app = new CalmJobs7b0e(gd, address(this));
        guest = newActor();
        another = newActor();
        gd.mint(address(this), 10000 ether);
        gd.mint(address(guest), 10000 ether);
        gd.approve(address(app), 10000 ether);
        
    }

    function testExploitUnauthorizedCall() public {
        app.postTask("Flyer", 250 ether);
        expectRevert(guest, address(app), abi.encodeCall(app.cancelTask, (1)), "stranger cannot cancel a task");
        expectRevert(guest, address(app), abi.encodeCall(app.approveWork, (1, address(guest))), "stranger cannot pay themselves");
        assertEq(app.openJobs(), 1, "the task remains open");
    }

    function testExploitReentrancy() public {
        gd.observe(this);
        app.postTask("Flyer", 250 ether);
        assertEq(gd.callbacks(), 1, "ERC20 observer ran during payment");
        assertTrue(nestedBlocked, "the nested operation was blocked");
        assertEq(app.openJobs(), 1, "funded exactly one task");
    }

    function onFixturePayment() external {
        require(msg.sender == address(gd));
        try app.postTask("Second", 250 ether) {} catch { nestedBlocked = true; }
    }

    function testOwnerIsTheWalletPassedIn() public {
        assertEq(app.publisher(), address(this), "the wallet passed in is the publisher");
    }

    
}
