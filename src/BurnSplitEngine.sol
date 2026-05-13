// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Math} from "@openzeppelin/contracts/utils/math/Math.sol";
import {Pausable} from "@openzeppelin/contracts/utils/Pausable.sol";
import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import {VRFConsumerBaseV2Plus} from "@chainlink/contracts/vrf/dev/VRFConsumerBaseV2Plus.sol";
import {IVRFCoordinatorV2Plus} from "@chainlink/contracts/vrf/dev/interfaces/IVRFCoordinatorV2Plus.sol";
import {VRFV2PlusClient} from "@chainlink/contracts/vrf/dev/libraries/VRFV2PlusClient.sol";
import {IFeeCallback} from "../src/GASToken.sol";
import {GASToken} from "../src/GASToken.sol";

/// @notice Core engine: receives fee callbacks from GASToken, burns 40%,
///         accumulates 60% in pool, distributes periodically (90% proportional + 10% VRF lottery).
contract BurnSplitEngine is VRFConsumerBaseV2Plus, Pausable, ReentrancyGuard, IFeeCallback {
    using Math for uint256;

    // ── Immutable references ──
    GASToken public immutable token;

    // ── Burn / pool ratios ──
    uint256 public constant BURN_RATIO = 40;       // 40% burned
    uint256 public constant POOL_RATIO = 60;        // 60% pooled
    uint256 public constant PROPORTIONAL_RATIO = 90; // 90% of pool → proportional
    uint256 public constant RATIO_DENOMINATOR = 100;

    // ── Pool state ──
    uint256 public proportionalPool;
    uint256 public lotteryPool;
    uint256 public totalBurned;

    // ── Distribution timing ──
    uint256 public constant PERIOD_DURATION = 86400; // 24h
    uint256 public lastDistributionTime;

    // ── Bootstrapping phases ──
    uint256 public constant BOOTSTRAPPING_DAYS = 90;
    uint256 public constant DEVELOPMENT_DAYS = 180;
    uint256 public immutable bootstrappingEnd;
    uint256 public immutable developmentEnd;
    uint256 public constant CAP_BOOTSTRAPPING = 20 ether;
    uint256 public constant CAP_DEVELOPMENT = 15 ether;
    uint256 public constant CAP_STANDARD = 10 ether;

    // ── Holder tracking ──
    address[] public holderList;
    mapping(address => uint256) public holderIndex; // 1-indexed; 0 = not in list
    mapping(address => uint256) public holderSince;  // timestamp of last receive

    // ── Rewards ──
    mapping(address => uint256) public pendingRewards;

    // ── Lottery winner tracking ──
    mapping(uint256 => address) public lotteryWinnerForCycle;
    uint256 public currentCycle;
    // ── VRF state ──
    bytes32 public keyHash;
    uint256 public subId;
    uint16 public constant REQUEST_CONFIRMATIONS = 3;
    uint32 public callbackGasLimit = 200_000;

    struct VRFRequest {
        bool active;
        uint256 lotteryAmount;
        uint256 totalWeight;
    }
    mapping(uint256 => VRFRequest) public vrfRequests; // requestId → data

    // ── Events ──
    event FeeProcessed(address indexed from, address indexed to, uint256 fee, uint256 burned, uint256 pooled);
    event DistributionTriggered(uint256 cycle, uint256 proportionalPool, uint256 lotteryPool, uint256 totalWeighted);
    event ProportionalReward(address indexed holder, uint256 amount, uint256 weight);
    event LotteryWinnerSelected(uint256 indexed cycle, address indexed winner, uint256 amount);
    event RewardsClaimed(address indexed holder, uint256 amount);
    event Burned(uint256 amount, uint256 totalBurned);
    event MaxGasCapUpdated(uint256 oldCap, uint256 newCap);
    event HolderAdded(address indexed holder);
    event HolderRemoved(address indexed holder);

    error NotToken();
    error DistributionTooEarly(uint256 availableAt);
    error NoPoolToDistribute();
    error VRFRequestAlreadyPending();
    error NoVRFRequest();
    error NoLotteryWinner();
    error InvalidVRFCoordinator();

    constructor(
        address _token,
        address _vrfCoordinator,
        bytes32 _keyHash,
        uint256 _subId
    ) VRFConsumerBaseV2Plus(_vrfCoordinator) {
        if (_token == address(0) || _vrfCoordinator == address(0)) revert InvalidVRFCoordinator();
        token = GASToken(_token);
        keyHash = _keyHash;
        subId = _subId;
        lastDistributionTime = block.timestamp;
        bootstrappingEnd = block.timestamp + BOOTSTRAPPING_DAYS * 86400;
        developmentEnd = block.timestamp + DEVELOPMENT_DAYS * 86400;
        _pause(); // start paused until owner configures & unpauses
    }

    // ── Modifiers ──

    modifier onlyToken() {
        if (msg.sender != address(token)) revert NotToken();
        _;
    }

    // ── IFeeCallback: called by GASToken._update ──

    function onFeeDeducted(
        address from,
        address to,
        uint256 /*amount*/,
        uint256 fee
    ) external override onlyToken nonReentrant whenNotPaused {
        // 1. Split: 40% burn, 60% pool
        uint256 burnAmount = fee * BURN_RATIO / RATIO_DENOMINATOR;
        uint256 poolAmount = fee - burnAmount;

        // 2. Burn 40% immediately
        token.burn(burnAmount);
        totalBurned += burnAmount;
        emit Burned(burnAmount, totalBurned);

        // 3. Split pool: 90% proportional, 10% lottery
        uint256 prop = poolAmount * PROPORTIONAL_RATIO / RATIO_DENOMINATOR;
        uint256 lotto = poolAmount - prop;
        proportionalPool += prop;
        lotteryPool += lotto;

        // 4. Update holder tracking for sender
        _updateHolderAfterSend(from);

        // 5. Update holder tracking for receiver
        _updateHolderAfterReceive(to);

        emit FeeProcessed(from, to, fee, burnAmount, poolAmount);
    }

    // ── Internal: holder weight tracking ──

    function _updateHolderAfterSend(address account) internal {
        uint256 bal = token.balanceOf(account);
        if (bal == 0 && holderIndex[account] != 0) {
            _removeHolder(account);
            return;
        }
        // Add sender to holder list if not already present
        if (bal > 0 && holderIndex[account] == 0) {
            holderList.push(account);
            holderIndex[account] = holderList.length;
            holderSince[account] = block.timestamp;
            emit HolderAdded(account);
        }
    }

    function _updateHolderAfterReceive(address account) internal {
        uint256 bal = token.balanceOf(account);
        if (bal == 0) return;

        if (holderIndex[account] == 0) {
            // New holder
            holderList.push(account);
            holderIndex[account] = holderList.length;
            holderSince[account] = block.timestamp;
            emit HolderAdded(account);
        } else {
            // Existing holder receiving more: reset holding time
            // (incentivizes holding, not accumulating new tokens to dilute others)
            holderSince[account] = block.timestamp;
        }
    }

    function _removeHolder(address account) internal {
        uint256 idx = holderIndex[account];
        if (idx == 0) return;

        uint256 lastIdx = holderList.length;
        if (idx != lastIdx) {
            address last = holderList[lastIdx - 1];
            holderList[idx - 1] = last;
            holderIndex[last] = idx;
        }
        holderList.pop();
        holderIndex[account] = 0;
        holderSince[account] = 0;
        emit HolderRemoved(account);
    }

    // ── Public: weight query ──

    function getWeight(address account) public view returns (uint256) {
        uint256 bal = token.balanceOf(account);
        if (bal == 0 || holderSince[account] == 0) return 0;

        uint256 daysHeld = (block.timestamp - holderSince[account]) / 86400;
        if (daysHeld == 0) return 0; // < 24h cooldown
        if (daysHeld > 365) daysHeld = 365;

        // weight = balance * sqrt(daysHeld) / 1e9  (normalize to avoid overflow)
        uint256 sqrtDays = Math.sqrt(daysHeld);
        return bal * sqrtDays / 1e9;
    }

    // ── Distribution trigger (permissionless, once per 24h) ──

    function triggerDistribution() external nonReentrant whenNotPaused {
        if (block.timestamp < lastDistributionTime + PERIOD_DURATION) {
            revert DistributionTooEarly(lastDistributionTime + PERIOD_DURATION);
        }
        if (proportionalPool == 0 && lotteryPool == 0) revert NoPoolToDistribute();

        // 1. Compute total weighted balance by iterating holders
        uint256 totalWeight;
        uint256 len = holderList.length;
        for (uint256 i = 0; i < len; i++) {
            totalWeight += getWeight(holderList[i]);
        }

        currentCycle++;

        // 2. Distribute 90% proportional pool
        uint256 propPool = proportionalPool;
        if (propPool > 0 && totalWeight > 0) {
            for (uint256 i = 0; i < len; i++) {
                address holder = holderList[i];
                uint256 w = getWeight(holder);
                if (w > 0) {
                    uint256 share = propPool * w / totalWeight;
                    pendingRewards[holder] += share;
                    emit ProportionalReward(holder, share, w);
                }
            }
        }
        proportionalPool = 0;

        // 3. Lottery: request VRF if there's a lottery pool
        uint256 lottoPool = lotteryPool;
        lotteryPool = 0;

        if (lottoPool > 0 && totalWeight > 0) {
            _requestVRFLottery(lottoPool, totalWeight);
        }

        lastDistributionTime = block.timestamp;
        _updateMaxGasCap();

        emit DistributionTriggered(currentCycle, propPool, lottoPool, totalWeight);
    }

    function _requestVRFLottery(uint256 lottoAmount, uint256 totalWeight) internal {
        // Request 1 random word from VRF
        uint256 requestId = s_vrfCoordinator.requestRandomWords(
            VRFV2PlusClient.RandomWordsRequest({
                keyHash: keyHash,
                subId: subId,
                requestConfirmations: REQUEST_CONFIRMATIONS,
                callbackGasLimit: callbackGasLimit,
                numWords: 1,
                extraArgs: VRFV2PlusClient._argsToBytes(
                    VRFV2PlusClient.ExtraArgsV1({nativePayment: false})
                )
            })
        );

        vrfRequests[requestId] = VRFRequest({
            active: true,
            lotteryAmount: lottoAmount,
            totalWeight: totalWeight
        });
    }

    // ── VRF callback ──

    function fulfillRandomWords(
        uint256 requestId,
        uint256[] calldata randomWords
    ) internal override {
        VRFRequest memory req = vrfRequests[requestId];
        if (!req.active) revert NoVRFRequest();

        uint256 randomWord = randomWords[0];
        uint256 totalWeight = req.totalWeight;
        uint256 lottoAmount = req.lotteryAmount;

        if (totalWeight == 0) return;

        // Select winner: iterate holders, find where cumulative weight >= target
        uint256 target = randomWord % totalWeight;
        uint256 cumulative;
        address winner;

        uint256 len = holderList.length;
        for (uint256 i = 0; i < len; i++) {
            address holder = holderList[i];
            uint256 w = getWeight(holder);
            if (w == 0) continue;
            cumulative += w;
            if (cumulative > target) {
                winner = holder;
                break;
            }
        }

        // Fallback: if no winner found (shouldn't happen), give to first holder with weight
        if (winner == address(0)) {
            for (uint256 i = 0; i < len; i++) {
                if (getWeight(holderList[i]) > 0) {
                    winner = holderList[i];
                    break;
                }
            }
        }

        if (winner != address(0)) {
            pendingRewards[winner] += lottoAmount;
            lotteryWinnerForCycle[currentCycle] = winner;
            emit LotteryWinnerSelected(currentCycle, winner, lottoAmount);
        }

        delete vrfRequests[requestId];
    }

    // ── Claim ──

    function claimRewards() external nonReentrant whenNotPaused {
        uint256 amount = pendingRewards[msg.sender];
        if (amount == 0) return;
        pendingRewards[msg.sender] = 0;
        token.transfer(msg.sender, amount);
        emit RewardsClaimed(msg.sender, amount);
    }

    // ── Automatic maxGasCap adjustment ──

    function currentMaxGasCap() public view returns (uint256) {
        if (block.timestamp < bootstrappingEnd) return CAP_BOOTSTRAPPING;
        if (block.timestamp < developmentEnd) return CAP_DEVELOPMENT;
        return CAP_STANDARD;
    }

    function _updateMaxGasCap() internal {
        uint256 cap = currentMaxGasCap();
        uint256 currentCap = token.maxFee();
        if (currentCap != cap) {
            emit MaxGasCapUpdated(currentCap, cap);
            // token.setMaxFee(cap) must be called by token owner (multisig)
            // after reading this event — separation of concerns.
        }
    }

    // ── Admin ──

    function setKeyHash(bytes32 _keyHash) external onlyOwner {
        keyHash = _keyHash;
    }

    function setSubId(uint256 _subId) external onlyOwner {
        subId = _subId;
    }

    function setCallbackGasLimit(uint32 _limit) external onlyOwner {
        callbackGasLimit = _limit;
    }

    function pause() external onlyOwner {
        _pause();
    }

    function unpause() external onlyOwner {
        _unpause();
    }

    // ── View helpers ──

    function holderCount() external view returns (uint256) {
        return holderList.length;
    }

    function totalPool() external view returns (uint256) {
        return proportionalPool + lotteryPool;
    }

    function getCurrentPhase() external view returns (string memory) {
        if (block.timestamp < bootstrappingEnd) return "bootstrapping";
        if (block.timestamp < developmentEnd) return "development";
        return "standard";
    }
}
