# CoreX

## Overview

**CoreX** is a **decentralized Automated Market Maker (AMM)** that enables **trustless token swaps and liquidity pooling** between SIP-010 compliant fungible tokens on the Stacks blockchain. It provides the core mechanics for users to **create pools**, **add or remove liquidity**, and **perform token swaps** using an algorithmic pricing model based on pool reserves.

## Key Features

* **Liquidity Pool Creation**: Users can create token pairs and establish new liquidity pools.
* **Dynamic Token Swaps**: Executes token swaps using a constant product formula while maintaining price equilibrium.
* **Liquidity Provisioning**: Users can add or remove liquidity to earn proportional pool shares.
* **Fee Mechanism**: Collects a configurable 0.3% trading fee from swaps, stored for governance or redistribution.
* **On-Chain Accounting**: All liquidity shares, reserves, and fees are managed transparently on-chain.
* **Slip Protection**: Built-in validation checks protect users from price slippage and low liquidity scenarios.

## Contract Components

### Constants

* **`FEE-RATE`**: 0.3% applied on swap transactions.
* **`MINIMUM-LIQUIDITY`**: Ensures minimum threshold liquidity to prevent pool underflows.
* **Error Constants**: Define precise revert reasons for insufficient liquidity, invalid amounts, slippage, or missing pools.

### Data Variables

* **`pool-counter`**: Tracks total number of liquidity pools created.
* **`total-fee-collected`**: Accumulates all swap fees collected by the protocol.

### Data Maps

* **`liquidity-pools`**: Records details of each pool including reserves, token addresses, and total shares.
* **`liquidity-positions`**: Tracks liquidity provider contributions and share balances.
* **`token-pairs`**: Maps token combinations to their corresponding pool IDs.

### Core Functions

#### Pool Management

* **`create-pool`**: Initializes a new pool with two SIP-010 tokens and deposits initial liquidity.
* **`get-pool`** / **`get-pool-by-tokens`**: Retrieves detailed information about an existing pool.

#### Liquidity Management

* **`add-liquidity`**: Adds token reserves to an existing pool and mints new liquidity shares.
* **`remove-liquidity`**: Burns liquidity shares to redeem underlying token amounts.
* **`calculate-share-value`**: Estimates how many tokens correspond to a given number of liquidity shares.

#### Token Swapping

* **`swap-tokens`**: Swaps one token for another within a pool using the constant product (x*y=k) formula.
* **`get-amount-out`**: Calculates estimated output tokens before performing a swap.

### Read-Only Functions

* **`get-pool-count`**: Returns the total number of created pools.
* **`get-total-fees-collected`**: Displays accumulated protocol fees.
* **`get-liquidity-position`**: Shows liquidity share balance and last activity timestamp for a user.

## Summary

**CoreX** delivers a fundamental AMM infrastructure for decentralized trading and liquidity management on Stacks. Its design ensures **efficient swaps, transparent pool operations, and proportional rewards** for liquidity providers. By automating market-making through mathematical reserves balancing, CoreX removes intermediaries and enables fully decentralized token exchange.
