// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.22;

import "lib/forge-std/src/Test.sol";
import "../src/MMarket.sol";
import "lib/solmate/src/tokens/ERC20.sol";

contract FeeOnTransferToken is ERC20 {
    constructor() ERC20("Fee Token", "FEE", 18) {}

    function mint(address to, uint256 amount) external {
        _mint(to, amount);
    }

    function transferFrom(address from, address to, uint256 amount)
        public
        override
        returns (bool)
    {
        super.transferFrom(from, to, amount);

        uint256 fee = amount / 10;
        if (fee > 0) {
            _burn(to, fee);
        }

        return true;
    }
}

contract MMarketFeeOnTransferTest is Test {
    MMarket market;
    FeeOnTransferToken token;

    address feeDepositor = address(0x1111);
    address reserveDepositor = address(0x2222);

    function setUp() public {
        market = new MMarket();
        market.initialize();
        market.setOperator(address(this));

        token = new FeeOnTransferToken();

        // Reserve depositor deposits 20; market receives 18.
        token.mint(reserveDepositor, 20 ether);
        vm.prank(reserveDepositor);
        token.approve(address(market), 20 ether);
        _deposit(reserveDepositor, 20 ether);

        // Fee depositor deposits 100; market receives 90.
        token.mint(feeDepositor, 100 ether);
        vm.prank(feeDepositor);
        token.approve(address(market), 100 ether);
        _deposit(feeDepositor, 100 ether);
    }

    function _deposit(address user, uint256 amount) internal {
        MMarketOperations.Operation[] memory ops =
            new MMarketOperations.Operation[](1);

        ops[0] = MMarketOperations.Operation(
            MMarketOperations.OperationType.Deposit,
            user,
            user,
            address(token),
            address(0),
            amount,
            0,
            ""
        );

        market.operate(ops);
    }

    function _withdraw(address user, uint256 amount) internal {
        MMarketOperations.Operation[] memory ops =
            new MMarketOperations.Operation[](1);

        ops[0] = MMarketOperations.Operation(
            MMarketOperations.OperationType.Withdraw,
            user,
            user,
            address(token),
            address(0),
            amount,
            0,
            ""
        );

        market.operate(ops);
    }

    function test_feeOnTransferCreatesInsolventInternalBalances() public {
        // Actual market balance: 18 + 90 = 108.
        assertEq(token.balanceOf(address(market)), 108 ether);

        // Internal liabilities: 20 + 100 = 120.
        assertEq(
            market.userBalances(reserveDepositor, address(token)),
            20 ether
        );
        assertEq(
            market.userBalances(feeDepositor, address(token)),
            100 ether
        );

        // Fee depositor withdraws 100.
        _withdraw(feeDepositor, 100 ether);

        assertEq(token.balanceOf(feeDepositor), 100 ether);
        assertEq(token.balanceOf(address(market)), 8 ether);

        // Reserve depositor cannot withdraw their 20-token balance.
        MMarketOperations.Operation[] memory ops =
            new MMarketOperations.Operation[](1);

        ops[0] = MMarketOperations.Operation(
            MMarketOperations.OperationType.Withdraw,
            reserveDepositor,
            reserveDepositor,
            address(token),
            address(0),
            20 ether,
            0,
            ""
        );

        vm.expectRevert();
        market.operate(ops);
    }
}
