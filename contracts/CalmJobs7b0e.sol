// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";

import {GoodSavings} from "./goodbuild/GoodSavings.sol";
import {GoodBuildContext} from "./goodbuild/GoodBuildContext.sol";
import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import {ShortString, ShortStrings} from "@openzeppelin/contracts/utils/ShortStrings.sol";

contract CampusPot is GoodSavings {
    constructor(IERC20 gd_) GoodSavings(gd_) {}
}

error InvalidContribution();
error InvalidPublisher();
error AlreadySetUp();

abstract contract PooledCampusApp is ReentrancyGuard, GoodBuildContext {
    using SafeERC20 for IERC20;
    IERC20 public immutable gd;
    CampusPot public pot;
    address public publisher;
    // A shared master copy (D252): deployed once with publisher_ = 0. Each person's app is then a tiny pointer to it
    // (EIP-1167), set up by setUp() while the pointer is being created, with its own fresh pointer to potTemplate.
    CampusPot public immutable potTemplate;
    ShortString private immutable goal;

    // The person's own wallet, passed in: the app is deployed by GoodBuild's daily contract (CREATE2), so
    // msg.sender here would be that contract, and nobody could ever use the publisher's functions.
    constructor(IERC20 gd_, string memory goal_, address publisher_) {
        gd = gd_;
        goal = ShortStrings.toShortString(goal_);
        if (publisher_ == address(0)) {
            potTemplate = new CampusPot(gd_);
        } else {
            _start(publisher_, new CampusPot(gd_));
        }
    }

    /// Runs only while a pointer to the master is being created: a contract has no code until its creation ends, so
    /// this can never run on the master itself, on a standalone app, on a pointer that is already live, or twice.
    /// pot_ must be a new, empty pointer to potTemplate (the pointer's creation code makes it just before).
    function setUp(address publisher_, CampusPot pot_) external {
        if (address(this).code.length != 0 || address(potTemplate) == address(0)) revert AlreadySetUp();
        bytes32 copy = keccak256(abi.encodePacked(hex"363d3d373d3d3d363d73", address(potTemplate), hex"5af43d82803e903d91602b57fd5bf3"));
        if (address(pot_).codehash != copy || pot_.goalCount() != 0) revert InvalidContribution();
        _start(publisher_, pot_);
    }

    function _start(address publisher_, CampusPot pot_) private {
        if (publisher_ == address(0)) revert InvalidPublisher();
        publisher = publisher_;
        pot = pot_;
        pot_.createGoal(ShortStrings.toString(goal), 0, 0);
        _begin();
    }

    /// A product's own starting values, for a standalone app and a pointer alike.
    function _begin() internal virtual {}

    function _collect(address from, uint256 amount) internal {
        if (amount == 0) revert InvalidContribution();
        gd.safeTransferFrom(from, address(this), amount);
        gd.forceApprove(address(pot), amount);
        pot.deposit(1, amount);
    }

    function _pay(address recipient, uint256 amount) internal {
        pot.withdraw(1, amount);
        gd.safeTransfer(recipient, amount);
    }
}

error InvalidTaskTitle();
error TaskUnavailable();
error InvalidDeliveryNote();
error PosterMayApproveOpenTask();
error NoSubmission();
error PosterMayCancelOpenTask();
error UnknownTask();

contract CalmJobs7b0e is PooledCampusApp {
    struct Entry {
        uint256 id;
        string title;
        address person;
        uint256 amount;
        uint8 state;
    }

    Entry[] private jobs;
    mapping(uint256 => mapping(address => string)) public submission;
    mapping(uint256 => address[]) private applicants;
    uint256 public openJobs;
    uint256 public paidOut;
    event WorkSubmitted(uint256 indexed id, address indexed applicant, string delivery);
    event WorkPaid(uint256 indexed id, address indexed applicant);

    constructor(IERC20 gd_, address publisher_) PooledCampusApp(gd_, "Department task rewards", publisher_) {}

    function postTask(string calldata title, uint256 reward) external nonReentrant {
        if (!(bytes(title).length > 0 && bytes(title).length <= 96)) revert InvalidTaskTitle();
        _collect(_msgSender(), reward);
        jobs.push(Entry(jobs.length + 1, title, _msgSender(), reward, 0));
        ++openJobs;
    }

    function submitWork(uint256 id, string calldata delivery) external {
        Entry storage job = _job(id);
        if (!(job.person != _msgSender() && job.state == 0)) revert TaskUnavailable();
        if (!(bytes(delivery).length > 0 && bytes(delivery).length <= 96)) revert InvalidDeliveryNote();
        if (bytes(submission[id][_msgSender()]).length == 0) applicants[id].push(_msgSender());
        submission[id][_msgSender()] = delivery;
        emit WorkSubmitted(id, _msgSender(), delivery);
    }

    function approveWork(uint256 id, address applicant) external nonReentrant {
        Entry storage job = _job(id);
        if (!(job.person == _msgSender() && job.state == 0)) revert PosterMayApproveOpenTask();
        if (bytes(submission[id][applicant]).length == 0) revert NoSubmission();
        job.state = 1;
        --openJobs;
        paidOut += job.amount;
        _pay(applicant, job.amount);
        emit WorkPaid(id, applicant);
    }

    function cancelTask(uint256 id) external nonReentrant {
        Entry storage job = _job(id);
        if (!(job.person == _msgSender() && job.state == 0)) revert PosterMayCancelOpenTask();
        job.state = 2;
        --openJobs;
        _pay(_msgSender(), job.amount);
    }

    function _job(uint256 id) private view returns (Entry storage job) {
        if (!(id > 0 && id <= jobs.length)) revert UnknownTask();
        return jobs[id - 1];
    }

    function dashboard(address user) external view returns (uint256[4] memory m, Entry[] memory rows) {
        m = [openJobs, paidOut, jobs.length, 0];
        uint256 size = jobs.length < 8 ? jobs.length : 8;
        uint256 extra;
        for (uint256 i; i < size; ++i) extra += _reviewCount(jobs[jobs.length - 1 - i], user);
        rows = new Entry[](size + extra);
        uint256 at;
        for (uint256 i; i < size; ++i) {
            Entry storage job = jobs[jobs.length - 1 - i];
            rows[at++] = job;
            uint256 reviewCount = _reviewCount(job, user);
            address[] storage people = applicants[job.id];
            for (uint256 j; j < reviewCount; ++j) {
                address person = people[people.length - 1 - j];
                rows[at++] = Entry(job.id, submission[job.id][person], person, job.amount, 3);
            }
        }
    }

    function _reviewCount(Entry storage job, address user) private view returns (uint256) {
        if (job.person != user || job.state != 0) return 0;
        uint256 count = applicants[job.id].length;
        return count < 3 ? count : 3;
    }
}
