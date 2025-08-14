pragma solidity ^0.8.20;

import {Test} from "forge-std/Test.sol";
import {console} from "forge-std/console.sol";
import {BasicPool} from "../src/BasicPool.sol";
import {TokenA} from "../src/TokenA.sol";
import {TokenB} from "../src/TokenB.sol";


contract BasicPoolTest is Test{
    BasicPool pool;
    TokenA tokenA;
    TokenB tokenB;

    // Lp address 
    address[] public lps = [address(0x1),address(0x2),address(0x3)];

    address[] public swappers = [
        address(0x4),
        address(0x5),
        address(0x6),
        address(0x7),
        address(0x8),
        address(0x9)
    ];

    function setUp() public{
        tokenA = new TokenA(address(this));
        tokenB = new TokenB(address(this));
        pool = new BasicPool();

        pool.setTokenA(address(tokenA));
        pool.setTokenB(address(tokenB));

        // fund users 
        uint256 mintAmount = 1000 ether;
        for (uint i = 0; i< lps.length; i++){
            tokenA.mint(lps[i], mintAmount);
            tokenB.mint(lps[i], mintAmount);
            vm.prank(lps[i]);
            tokenA.approve(address(pool),type(uint256).max);
             vm.prank(lps[i]);
            tokenB.approve(address(pool), type(uint256).max);
        }

        for (uint i =0 ; i<swappers.length;i++){
            tokenA.mint(swappers[i],mintAmount);
            tokenB.mint(swappers[i],mintAmount);
            vm.prank(swappers[i]);
            tokenA.approve(address(pool),type(uint256).max);
            vm.prank(swappers[i]);
            tokenB.approve(address(pool), type(uint256).max);
        }

    }

    function test_AddLiquidity() public{
        vm.prank(lps[0]);
        pool.addLiquidity(100 ether, 100 ether);

        assertEq(pool.reserviorA(), 100 ether,"Incorrect Token A reserve");
        assertEq(pool.reserviorB(), 100 ether,"Incorrect Token B reserve");

         assertEq(
            pool.liquidityProvided(lps[0]),
            sqrt(100 ether * 100 ether),
            "Incorrect liquidity tracking"
        );
    }

    function test_MultipleLiquidityProviders() public {
        // First LP
        vm.prank(lps[0]);
        pool.addLiquidity(100 ether, 100 ether);
        uint256 initialAmountOfLP = pool.liquidityProvided(lps[0]);

        // Second LP
        vm.prank(lps[1]);
        pool.addLiquidity(50 ether, 50 ether);

        assertApproxEqRel(
            pool.liquidityProvided(lps[1]),
            initialAmountOfLP / 2,
            1e16, // 1% tolerance
            "Second LP should get half of initial LP tokens"
        );
    }

     function test_RemoveLiquidity() public {
        vm.prank(lps[0]);
        pool.addLiquidity(1000 ether, 1000 ether);

        uint256 initialBalanceA = tokenA.balanceOf(lps[0]);
        uint256 initialBalanceB = tokenB.balanceOf(lps[0]);

        vm.prank(lps[0]);
        pool.removeliquidity();

        assertGt(
            tokenA.balanceOf(lps[0]),
            initialBalanceA,
            "Should receive Token A back"
        );
        assertGt(
            tokenB.balanceOf(lps[0]),
            initialBalanceB,
            "Should receive Token B back"
        );
        assertEq(pool.liquidityProvided(lps[0]), 0, "Liquidity not cleared");
    }

    function test_EdgeCases() public {
        vm.prank(lps[0]);
        vm.expectRevert("Amounts must be > 0");
        pool.addLiquidity(0, 100 ether);

        vm.prank(swappers[0]);
        vm.expectRevert("Amount must be > 0");
        pool.swapAforB(0,0);

        vm.prank(lps[0]);
        vm.expectRevert("No liquidity to remove");
        pool.removeliquidity();
    }


    // Helper function for approximate square root
    function sqrt(uint256 x) private pure returns (uint256 y) {
        uint256 z = (x + 1) / 2;
        y = x;
        while (z < y) {
            y = z;
            z = (x / z + z) / 2;
        }
    }

}