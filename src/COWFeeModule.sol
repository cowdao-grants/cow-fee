// SPDX-License-Identifier: GPL-3.0-or-later
pragma solidity ^0.8;

import {ISafe} from "./interfaces/ISafe.sol";
import {IGPv2Settlement} from "./interfaces/IGPv2Settlement.sol";
import {IERC20} from "./interfaces/IERC20.sol";
import {IWrappedNativeToken} from "./interfaces/IWrappedNativeToken.sol";
import {GPv2Order} from "./libraries/GPv2Order.sol";

/// @notice Safe module that lets a keeper sell the tokens held by `targetSafe` for the wrapped native token
///         through CoW Protocol. Orders are owned by the Safe itself and authorised with pre-signatures, so
///         the Safe does not need to be a solver and no call goes through `GPv2Settlement.settle`.
contract COWFeeModule {
    error OnlyKeeper();
    error BuyAmountTooSmall();

    ISafe public immutable targetSafe;
    address public immutable wrappedNativeToken;
    address public immutable keeper;
    bytes32 public immutable domainSeparator;
    bytes32 public immutable appData;
    IGPv2Settlement public immutable settlement;
    address public immutable vaultRelayer;
    address public immutable receiver;
    uint256 public immutable minOut;

    struct Revocation {
        address token;
        address spender;
    }

    struct SwapToken {
        address token;
        uint256 sellAmount;
        uint256 buyAmount;
    }

    modifier onlyKeeper() {
        if (msg.sender != keeper) {
            revert OnlyKeeper();
        }
        _;
    }

    constructor(
        address _settlement,
        address _targetSafe,
        address _wrappedNativeToken,
        address _keeper,
        bytes32 _appData,
        address _receiver,
        uint256 _minOut
    ) {
        settlement = IGPv2Settlement(_settlement);
        vaultRelayer = settlement.vaultRelayer();
        targetSafe = ISafe(_targetSafe);
        wrappedNativeToken = _wrappedNativeToken;
        keeper = _keeper;
        domainSeparator = settlement.domainSeparator();
        appData = _appData;
        receiver = _receiver;
        minOut = _minOut;
    }

    /// @notice Approve the vault relayer to spend the given tokens of the target Safe
    function approve(address[] calldata _tokens) external onlyKeeper {
        _approveAll(_tokens);
    }

    /// @notice Revoke the target Safe's approvals for the given tokens to the given spenders
    function revoke(Revocation[] calldata _revocations) external onlyKeeper {
        for (uint256 i = 0; i < _revocations.length;) {
            Revocation calldata revocation = _revocations[i];
            _execFromModule(revocation.token, 0, abi.encodeCall(IERC20.approve, (revocation.spender, 0)));

            unchecked {
                ++i;
            }
        }
    }

    /// @notice Pre-sign, on behalf of the target Safe, sell orders of the given tokens for the given amounts.
    ///         Optionally, also approve the tokens to be spent by the vault relayer.
    ///         The Safe's native token balance is wrapped once it reaches `minOut`, and its wrapped native
    ///         token balance is forwarded to `receiver` once it reaches `minOut` (unless `receiver` is the Safe).
    function drip(address[] calldata _approveTokens, SwapToken[] calldata _swapTokens) external onlyKeeper {
        _approveAll(_approveTokens);

        GPv2Order.Data memory order = GPv2Order.Data({
            sellToken: IERC20(address(0)),
            buyToken: IERC20(wrappedNativeToken),
            receiver: receiver,
            sellAmount: 0,
            buyAmount: 0,
            validTo: nextValidTo(),
            appData: appData,
            feeAmount: 0,
            kind: GPv2Order.KIND_SELL,
            partiallyFillable: true,
            sellTokenBalance: GPv2Order.BALANCE_ERC20,
            buyTokenBalance: GPv2Order.BALANCE_ERC20
        });

        for (uint256 i = 0; i < _swapTokens.length;) {
            SwapToken calldata swapToken = _swapTokens[i];
            if (swapToken.buyAmount < minOut) revert BuyAmountTooSmall();
            order.sellToken = IERC20(swapToken.token);
            order.sellAmount = swapToken.sellAmount;
            order.buyAmount = swapToken.buyAmount;

            _execFromModule(
                address(settlement), 0, abi.encodeCall(IGPv2Settlement.setPreSignature, (_orderUid(order), true))
            );

            unchecked {
                ++i;
            }
        }

        // Wrap the Safe's native token balance
        uint256 nativeBalance = address(targetSafe).balance;
        if (nativeBalance >= minOut) {
            _execFromModule(wrappedNativeToken, nativeBalance, abi.encodeCall(IWrappedNativeToken.deposit, ()));
        }

        // Forward the wrapped native token to the receiver
        if (receiver != address(targetSafe)) {
            uint256 wrappedNativeBalance = IERC20(wrappedNativeToken).balanceOf(address(targetSafe));
            if (wrappedNativeBalance >= minOut) {
                _execFromModule(
                    wrappedNativeToken, 0, abi.encodeCall(IERC20.transfer, (receiver, wrappedNativeBalance))
                );
            }
        }
    }

    /// @notice The `validTo` that the orders will be createad with
    /// @dev deterministic so the script can push the orders before dripping onchain
    function nextValidTo() public view returns (uint32) {
        uint256 remainder = block.timestamp % 1 hours;
        return uint32((block.timestamp - remainder) + 2 hours);
    }

    function _approveAll(address[] calldata _tokens) internal {
        for (uint256 i = 0; i < _tokens.length;) {
            _execFromModule(_tokens[i], 0, abi.encodeCall(IERC20.approve, (vaultRelayer, type(uint256).max)));

            unchecked {
                ++i;
            }
        }
    }

    function _execFromModule(address _to, uint256 _value, bytes memory _cd) internal {
        (bool success, bytes memory returnData) =
            targetSafe.execTransactionFromModuleReturnData(_to, _value, _cd, ISafe.Operation.Call);
        if (!success) {
            assembly ("memory-safe") {
                revert(add(returnData, 0x20), mload(returnData))
            }
        }
    }

    function _orderUid(GPv2Order.Data memory order) internal view returns (bytes memory) {
        bytes32 orderDigest = GPv2Order.hash(order, domainSeparator);
        return abi.encodePacked(orderDigest, address(targetSafe), order.validTo);
    }
}
