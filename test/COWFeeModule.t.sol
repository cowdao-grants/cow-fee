// SPDX-License-Identifier: GPL-3.0-or-later
pragma solidity ^0.8;

import {COWFeeModule, ISafe, IGPv2Settlement, GPv2Order, IERC20} from "src/COWFeeModule.sol";
import {Test, Vm} from "forge-std/Test.sol";

contract MockERC20 {
    mapping(address => mapping(address => uint256)) public allowance;
    mapping(address => uint256) public balanceOf;

    function approve(address to, uint256 amt) external {
        allowance[msg.sender][to] = amt;
    }

    function transfer(address to, uint256 amt) external {
        balanceOf[msg.sender] -= amt;
        balanceOf[to] += amt;
    }
}

contract RevertingERC20 {
    error ApproveDisabled();

    function approve(address, uint256) external pure {
        revert ApproveDisabled();
    }
}

contract COWFeeModuleTest is Test {
    address keeper = makeAddr("keeper");
    COWFeeModule module;
    MockERC20 mockToken;
    address constant targetSafe = 0x423cEc87f19F0778f549846e0801ee267a917935;
    address constant WETH = 0xC02aaA39b223FE8D0A0e5C4F27eAD9083C756Cc2;
    IGPv2Settlement constant settlement = IGPv2Settlement(0x9008D19f58AAbD9eD0D60971565AA8510560ab41);
    address vaultRelayer;
    address receiver = makeAddr("receiver");
    uint256 minOut = 0.01 ether;
    bytes32 appData = bytes32(0);

    event PreSignature(address indexed owner, bytes orderUid, bool signed);

    function setUp() external {
        module = new COWFeeModule(address(settlement), targetSafe, WETH, keeper, appData, receiver, minOut);
        vaultRelayer = module.vaultRelayer();
        mockToken = new MockERC20();

        vm.label(address(settlement), "settlement");
        vm.label(address(vaultRelayer), "vaultRelayer");
        vm.label(targetSafe, "targetSafe");
        vm.label(address(module), "module");
        vm.label(WETH, "WETH");

        enableModule(module);
    }

    function enableModule(COWFeeModule _module) internal {
        vm.prank(targetSafe);
        ISafe(targetSafe).enableModule(address(_module));
    }

    function testConstructor() external view {
        assertEq(address(module.settlement()), address(settlement), "settlement");
        assertEq(address(module.targetSafe()), targetSafe, "targetSafe");
        assertEq(module.wrappedNativeToken(), WETH, "wrappedNativeToken");
        assertEq(module.keeper(), keeper, "keeper");
        assertEq(module.appData(), appData, "appData");
        assertEq(module.receiver(), receiver, "receiver");
        assertEq(module.minOut(), minOut, "minOut");
        assertEq(module.domainSeparator(), settlement.domainSeparator(), "domainSeparator");
        assertEq(module.vaultRelayer(), settlement.vaultRelayer(), "vaultRelayer");
    }

    function testAuthApprove() external {
        address[] memory tokens = new address[](0);
        vm.expectRevert(COWFeeModule.OnlyKeeper.selector);
        module.approve(tokens);
    }

    function testAuthRevoke() external {
        COWFeeModule.Revocation[] memory revocations = new COWFeeModule.Revocation[](0);
        vm.expectRevert(COWFeeModule.OnlyKeeper.selector);
        module.revoke(revocations);
    }

    function testAuthDrip() external {
        COWFeeModule.SwapToken[] memory swapTokens = new COWFeeModule.SwapToken[](0);
        address[] memory approveTokens = new address[](0);
        vm.expectRevert(COWFeeModule.OnlyKeeper.selector);
        module.drip(approveTokens, swapTokens);
    }

    function testNextValidTo() external {
        vm.warp(10 hours + 123);
        assertEq(module.nextValidTo(), 12 hours, "nextValidTo not rounded to the hour + 2h");
    }

    function testApprove() external {
        assertEq(mockToken.allowance(targetSafe, vaultRelayer), 0, "current allowance not 0");

        address[] memory tokens = new address[](1);
        tokens[0] = address(mockToken);
        vm.prank(keeper);
        module.approve(tokens);

        assertEq(mockToken.allowance(targetSafe, vaultRelayer), type(uint256).max, "safe allowance not max");
        assertEq(mockToken.allowance(address(settlement), vaultRelayer), 0, "settlement allowance changed");
    }

    function testApproveBubblesUpRevert() external {
        RevertingERC20 badToken = new RevertingERC20();
        address[] memory tokens = new address[](1);
        tokens[0] = address(badToken);

        vm.prank(keeper);
        vm.expectRevert(RevertingERC20.ApproveDisabled.selector);
        module.approve(tokens);
    }

    function testRevoke() external {
        address[] memory tokens = new address[](1);
        tokens[0] = address(mockToken);
        vm.prank(keeper);
        module.approve(tokens);

        assertEq(mockToken.allowance(targetSafe, vaultRelayer), type(uint256).max, "current allowance not max");

        COWFeeModule.Revocation[] memory revocations = new COWFeeModule.Revocation[](1);
        revocations[0] = COWFeeModule.Revocation({token: address(mockToken), spender: vaultRelayer});
        vm.prank(keeper);
        module.revoke(revocations);

        assertEq(mockToken.allowance(targetSafe, vaultRelayer), 0, "allowance not 0");
    }

    function testDrip() external {
        deal(address(mockToken), targetSafe, 100 ether);

        uint32 nextValidTo = module.nextValidTo();
        bytes32 orderHash = GPv2Order.hash(
            GPv2Order.Data({
                sellToken: IERC20(address(mockToken)),
                buyToken: IERC20(WETH),
                receiver: receiver,
                sellAmount: 100 ether,
                buyAmount: minOut,
                validTo: nextValidTo,
                appData: bytes32(0),
                feeAmount: 0,
                kind: GPv2Order.KIND_SELL,
                partiallyFillable: true,
                sellTokenBalance: GPv2Order.BALANCE_ERC20,
                buyTokenBalance: GPv2Order.BALANCE_ERC20
            }),
            settlement.domainSeparator()
        );
        bytes memory expectedUid = abi.encodePacked(orderHash, targetSafe, nextValidTo);

        COWFeeModule.SwapToken[] memory swapTokens = new COWFeeModule.SwapToken[](1);
        swapTokens[0] = COWFeeModule.SwapToken({token: address(mockToken), buyAmount: minOut, sellAmount: 100 ether});

        address[] memory approveTokens = new address[](1);
        approveTokens[0] = address(mockToken);
        assertEq(mockToken.allowance(targetSafe, vaultRelayer), 0, "previousAllowance not 0");
        assertEq(settlement.preSignature(expectedUid), 0, "order already pre-signed");

        vm.expectEmit(true, false, false, true, address(settlement));
        emit PreSignature(targetSafe, expectedUid, true);
        vm.prank(keeper);
        module.drip(approveTokens, swapTokens);

        assertEq(mockToken.allowance(targetSafe, vaultRelayer), type(uint256).max, "postDripAllowance not uint.max");
        assertTrue(settlement.preSignature(expectedUid) != 0, "order not pre-signed for the safe");
        assertEq(mockToken.balanceOf(targetSafe), 100 ether, "sell token moved by drip");
    }

    function testDripWithBuyAmountTooSmall() external {
        deal(address(mockToken), targetSafe, 100 ether);

        COWFeeModule.SwapToken[] memory swapTokens = new COWFeeModule.SwapToken[](1);
        swapTokens[0] =
            COWFeeModule.SwapToken({token: address(mockToken), buyAmount: minOut - 1, sellAmount: 100 ether});

        address[] memory approveTokens = new address[](0);

        vm.prank(keeper);
        vm.expectRevert(COWFeeModule.BuyAmountTooSmall.selector);
        module.drip(approveTokens, swapTokens);
    }

    function testDripWeth() external {
        dripAndAssertBalances(0, minOut, minOut, "drip didn't transfer weth as expected");
    }

    function testDripNotEnoughWeth() external {
        dripAndAssertBalances(0, minOut - 1, 0, "drip modified WETH balance when no transfer was expected");
    }

    function testDripEth() external {
        dripAndAssertBalances(minOut, 0, minOut, "drip didn't wrap Ether and transfer WETH as expected");
    }

    function testDripNotEnoughEth() external {
        dripAndAssertBalances(minOut - 1, 0, 0, "drip modified WETH balance when no transfer was expected");
    }

    function testDripNotEnoughEthNorWeth() external {
        dripAndAssertBalances(minOut - 1, minOut - 1, 0, "drip modified WETH balance when no transfer was expected");
    }

    function testDripEthBelowMinOutWithEnoughWeth() external {
        // ETH below minOut stays in the safe, the WETH is forwarded
        dripAndAssertBalances(minOut - 1, minOut, minOut, "drip didn't forward only the WETH");
        assertEq(targetSafe.balance, minOut - 1, "ETH below minOut was wrapped");
    }

    function testDripEthAndWethBelowMinOutButEnoughCombined() external {
        // ETH is wrapped and pushes the WETH balance above minOut
        dripAndAssertBalances(minOut, minOut - 1, 2 * minOut - 1, "drip didn't forward the combined balance");
    }

    function testDripBothEthAndWeth() external {
        dripAndAssertBalances(
            minOut, minOut, 2 * minOut, "drip modified WETH balance by wrong amount (expected 2x minOut)"
        );
    }

    function testDripReceiverIsSafe() external {
        COWFeeModule selfModule =
            new COWFeeModule(address(settlement), targetSafe, WETH, keeper, appData, targetSafe, minOut);
        enableModule(selfModule);

        vm.deal(targetSafe, minOut);
        deal(WETH, targetSafe, minOut);

        vm.prank(keeper);
        selfModule.drip(new address[](0), new COWFeeModule.SwapToken[](0));

        assertEq(targetSafe.balance, 0, "ETH not wrapped");
        assertEq(IERC20(WETH).balanceOf(targetSafe), 2 * minOut, "WETH did not stay in the safe");
    }

    function dripAndAssertBalances(
        uint256 ethBalance,
        uint256 wethBalance,
        uint256 expectedSentWeth,
        string memory message
    ) internal {
        vm.deal(targetSafe, ethBalance);
        deal(WETH, targetSafe, wethBalance);

        uint256 safeTotalBefore = targetSafe.balance + IERC20(WETH).balanceOf(targetSafe);
        uint256 receiverTotalBefore = receiver.balance + IERC20(WETH).balanceOf(receiver);
        uint256 receiverWethBefore = IERC20(WETH).balanceOf(receiver);

        vm.prank(keeper);
        module.drip(new address[](0), new COWFeeModule.SwapToken[](0));

        uint256 safeTotalAfter = targetSafe.balance + IERC20(WETH).balanceOf(targetSafe);
        uint256 receiverTotalAfter = receiver.balance + IERC20(WETH).balanceOf(receiver);

        assertEq(IERC20(WETH).balanceOf(receiver) - receiverWethBefore, expectedSentWeth, message);
        assertEq(
            safeTotalBefore + receiverTotalBefore,
            safeTotalAfter + receiverTotalAfter,
            "ETH+WETH not conserved: balance of safe+receiver must remain constant"
        );
    }
}
