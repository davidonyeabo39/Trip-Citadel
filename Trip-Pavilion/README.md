# Travel Insurance Protocol Smart Contract

A decentralized travel insurance platform built on the Stacks blockchain that automates policy issuance, claim processing, and instant payouts for travel disruptions through smart contracts.

## Overview

This protocol enables travelers to purchase insurance coverage and file claims for various travel-related incidents including cancellations, flight delays, lost baggage, medical emergencies, and trip interruptions. The system uses blockchain technology to ensure transparent, automated, and trustless insurance operations.

## Features

- Automated policy creation and premium calculation
- Multi-tier coverage plans (Basic, Standard, Premium)
- Support for five incident types
- Automated claim processing and payouts
- Transparent on-chain record keeping
- Role-based access control for claim processors
- Policy cancellation with partial refunds

## Coverage Tiers

### Basic Tier
- Cancellation: 50% coverage
- Flight Delay: 10% coverage
- Baggage Loss: 20% coverage
- Medical: 80% coverage
- Trip Interruption: 40% coverage

### Standard Tier
- Cancellation: 75% coverage
- Flight Delay: 20% coverage
- Baggage Loss: 30% coverage
- Medical: 100% coverage
- Trip Interruption: 60% coverage

### Premium Tier
- Cancellation: 100% coverage
- Flight Delay: 30% coverage
- Baggage Loss: 50% coverage
- Medical: 100% coverage
- Trip Interruption: 80% coverage

## Contract Parameters

### Financial Limits
- Minimum Premium: 100,000 micro-STX
- Maximum Coverage: 100,000,000,000 micro-STX
- Minimum Trip Duration: 1 day
- Maximum Trip Duration: 365 days

### Time Parameters
- Claim Window: 4,320 blocks after trip end (approximately 30 days)
- Blocks Per Day: 144

### Collection Limits
- Maximum Policies Per User: 50
- Maximum Claims Per Policy: 10

## Core Functions

### Policy Management

#### create-policy
Creates a new insurance policy with premium payment.

```clarity
(create-policy 
  (coverage uint)
  (departure uint) 
  (return uint)
  (destination (string-ascii 100))
  (tier uint))
```

Parameters:
- coverage: Total coverage amount in micro-STX
- departure: Trip departure block height
- return: Trip return block height
- destination: Travel destination (max 100 characters)
- tier: Coverage tier (1=Basic, 2=Standard, 3=Premium)

Returns: Policy ID

#### cancel-policy
Cancels an active policy before trip departure with 50% premium refund.

```clarity
(cancel-policy (policy-id uint))
```

### Claim Management

#### file-claim
Submits an insurance claim for a policy incident.

```clarity
(file-claim
  (policy-id uint)
  (incident uint)
  (amount uint)
  (description (string-ascii 500))
  (evidence (string-ascii 64)))
```

Parameters:
- policy-id: Reference to the insurance policy
- incident: Type of incident (1-5)
- amount: Claim amount in micro-STX
- description: Incident description (max 500 characters)
- evidence: Hash of supporting evidence (max 64 characters)

Incident Types:
1. Cancellation
2. Flight Delay
3. Baggage Loss
4. Medical Emergency
5. Trip Interruption

Returns: Claim ID

#### process-claim
Approves or rejects a pending claim (authorized processors only).

```clarity
(process-claim (claim-id uint) (approve bool))
```

#### pay-claim
Executes payout for an approved claim.

```clarity
(pay-claim (claim-id uint))
```

#### auto-pay-delay
Automated payout specifically for flight delay claims.

```clarity
(auto-pay-delay (claim-id uint))
```

### Administrative Functions

#### fund-treasury
Adds funds to the contract treasury (owner only).

```clarity
(fund-treasury (amount uint))
```

#### authorize-processor
Grants claim processing authorization to an address (owner only).

```clarity
(authorize-processor (address principal))
```

#### revoke-processor
Removes claim processing authorization (owner only).

```clarity
(revoke-processor (address principal))
```

## Read-Only Functions

### get-policy
Returns complete information for a specific policy.

```clarity
(get-policy (policy-id uint))
```

### get-claim
Returns complete information for a specific claim.

```clarity
(get-claim (claim-id uint))
```

### get-user-policies
Returns all policy IDs owned by a user.

```clarity
(get-user-policies (user principal))
```

### get-policy-claims
Returns all claim IDs associated with a policy.

```clarity
(get-policy-claims (policy-id uint))
```

### get-stats
Returns protocol-wide statistics.

```clarity
(get-stats)
```

Returns:
- total-policies: Total number of policies created
- total-claims: Total number of claims filed
- premiums-collected: Total premiums received
- claims-paid: Total claims paid out
- treasury-balance: Current treasury balance

### get-coverage-rates
Returns coverage percentages for a specific tier.

```clarity
(get-coverage-rates (tier uint))
```

### quote-premium
Calculates premium cost for given policy parameters.

```clarity
(quote-premium (coverage uint) (departure uint) (return uint) (tier uint))
```

### is-processor
Checks if an address is an authorized claim processor.

```clarity
(is-processor (address principal))
```

## Policy Lifecycle

1. **Active**: Policy is in effect and can receive claims
2. **Expired**: Trip period has ended (automatically determined)
3. **Cancelled**: Policy cancelled by holder before trip
4. **Claimed**: Claim has been filed against the policy

## Claim Lifecycle

1. **Pending**: Claim submitted, awaiting review
2. **Approved**: Claim approved by processor
3. **Rejected**: Claim denied by processor
4. **Paid**: Payout executed to claimant

## Error Codes

- 100: Unauthorized access
- 101: Invalid policy parameters
- 102: Policy expired
- 103: Insufficient funds
- 104: Duplicate claim
- 105: Invalid claim parameters
- 106: Claim window closed
- 107: Already processed
- 108: Invalid amount
- 109: Inactive policy
- 110: Invalid date range
- 111: Policy limit reached
- 112: Claim limit reached
- 113: Invalid parameter
- 114: Invalid string

## Premium Calculation

Premiums are calculated based on:
- Coverage amount
- Trip duration
- Selected tier

Formula: `(coverage × base-rate × duration-factor) / 1,000,000`

Base rates by tier:
- Basic: 50 basis points
- Standard: 75 basis points
- Premium: 100 basis points

Duration factors:
- Up to 7 days: 100
- 8-30 days: 150
- 31+ days: 200

## Security Considerations

- Only policy holders can file claims
- Claims must be filed within 30 days of trip end
- Claim amounts are capped by coverage tier percentages
- Only authorized processors can approve/reject claims
- Treasury withdrawals require owner authorization
- All financial transactions use STX transfers

## Usage Example

### Purchase Insurance

```clarity
(contract-call? .travel-insurance create-policy 
  u50000000      ;; 50 STX coverage
  u1000000       ;; departure block
  u1001440       ;; return block (10 days later)
  "Paris, France"
  u2)            ;; Standard tier
```

### File a Claim

```clarity
(contract-call? .travel-insurance file-claim
  u1             ;; policy ID
  u2             ;; flight delay
  u10000000      ;; 10 STX claim
  "Flight delayed 8 hours"
  "ipfs://Qm...")
```

### Process and Pay Claim

```clarity
;; Approve claim (as authorized processor)
(contract-call? .travel-insurance process-claim u1 true)

;; Execute payout
(contract-call? .travel-insurance pay-claim u1)
```