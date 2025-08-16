# Soil Carbon Sequestration Tracker Smart Contract

A comprehensive blockchain-based system for tracking, verifying, and incentivizing soil carbon sequestration efforts on the Stacks blockchain.

## Overview

This smart contract enables landowners to register their land parcels, record carbon measurements, get verification from authorized validators, and earn rewards based on their carbon sequestration performance. The system promotes sustainable land management practices while providing transparent, immutable tracking of environmental impact.

## Core Features

### Land Registration
- Register land parcels with geographic coordinates and specifications
- Support for multiple land types: agricultural, forest, grassland, wetland, mixed
- Secure ownership tracking and parcel management
- Land area validation and coordinate verification

### Carbon Measurement Recording
- Record carbon content measurements with multiple methodologies
- Support for various measurement methods: soil sampling, remote sensing, laboratory analysis, field measurement, drone survey
- Timestamped measurements linked to specific land parcels
- Owner-only measurement recording with validation

### Third-Party Verification
- Authorized verifier system for measurement validation
- Independent verification prevents self-validation
- Verifier reward system to incentivize participation
- Transparent verification history and statistics

### Reward Calculation System
- Sophisticated reward algorithm based on carbon sequestration rates
- Minimum sequestration threshold requirements
- Quality multipliers based on land age and measurement history
- Ecosystem service bonuses for different land types
- Time-based performance factors

## Technical Specifications

### Constants
- Minimum sequestration rate: 5 tons CO2/hectare/year
- Base reward: 1000 STX micro-tokens per ton CO2 sequestered
- Verification reward: 50 STX micro-tokens per verification
- Maximum land area: 1,000,000 hectares per parcel
- Maximum carbon content: 10,000 tons per hectare

### Data Structures

#### Land Registry
```clarity
{
    owner: principal,
    latitude: int,
    longitude: int,
    area-hectares: uint,
    land-type: string-ascii,
    registration-date: uint,
    active: bool
}
```

#### Carbon Measurements
```clarity
{
    land-id: uint,
    measurer: principal,
    carbon-content: uint,
    measurement-date: uint,
    measurement-method: string-ascii,
    verified: bool,
    verifier: optional principal,
    verification-date: optional uint
}
```

## Public Functions

### Land Management
- `register-land(latitude, longitude, area-hectares, land-type)` - Register a new land parcel
- `deactivate-land(land-id)` - Deactivate a land parcel (owner only)

### Measurement Recording
- `record-measurement(land-id, carbon-content, measurement-method)` - Record carbon measurement
- `verify-measurement(measurement-id)` - Verify a measurement (authorized verifiers only)

### Verification System
- `authorize-verifier(verifier-principal)` - Authorize a new verifier (contract owner only)
- `revoke-verifier(verifier-principal)` - Revoke verifier authorization (contract owner only)

### Reward System
- `calculate-rewards(land-id)` - Calculate and allocate rewards for a land parcel
- `claim-rewards()` - Claim pending rewards
- `fund-contract(amount)` - Add funds to the contract for reward distribution

### Administrative
- `emergency-withdraw(amount)` - Emergency fund withdrawal (contract owner only)

## Read-Only Functions

### Information Retrieval
- `get-land-info(land-id)` - Retrieve land parcel information
- `get-measurement-info(measurement-id)` - Get measurement details
- `get-verifier-info(verifier)` - Get verifier statistics
- `get-owner-rewards(owner)` - Get owner reward information
- `get-contract-stats()` - Get overall contract statistics

### Analysis Functions
- `get-sequestration-analysis(land-id)` - Detailed sequestration analysis for a land parcel
- `estimate-rewards(land-id)` - Calculate potential rewards without state changes
- `lands-in-region(center-lat, center-lng, radius-km)` - Find lands within geographic region

## Reward Calculation Algorithm

The reward system uses a multi-factor approach:

1. **Base Reward**: Annual sequestration rate × land area × reward per ton
2. **Quality Multiplier**: Based on land registration age (up to 25% bonus)
3. **Ecosystem Bonus**: 
   - Forest: 50% bonus
   - Wetland: 25% bonus
   - Grassland: 10% bonus
   - Agricultural: 5% bonus
4. **Time Factor**: Performance consistency over time (50-200% multiplier)
5. **High Performance Bonus**: Additional 20% for rates above 2× minimum threshold

## Security Features

### Input Validation
- Comprehensive string validation and sanitization
- Coordinate boundary checking
- Amount validation with maximum limits
- Principal address validation

### Access Controls
- Owner-only functions for sensitive operations
- Verifier authorization system
- Self-verification prevention
- Active land requirement checks

### Error Handling
- Comprehensive error code system
- Graceful failure handling
- State consistency protection

## Usage Examples

### Register Land
```clarity
(contract-call? .soil-carbon-tracker register-land 
    40750000    ;; latitude (40.75 degrees * 1M for precision)
    -73980000   ;; longitude (-73.98 degrees * 1M for precision)
    100         ;; 100 hectares
    "agricultural")
```

### Record Measurement
```clarity
(contract-call? .soil-carbon-tracker record-measurement 
    u1                    ;; land-id
    u75                   ;; 75 tons CO2/hectare
    "soil-sampling")
```

### Verify Measurement
```clarity
(contract-call? .soil-carbon-tracker verify-measurement u1)
```

### Calculate Rewards
```clarity
(contract-call? .soil-carbon-tracker calculate-rewards u1)
```

## Error Codes

- `ERR_NOT_AUTHORIZED (u100)` - Unauthorized access attempt
- `ERR_LAND_NOT_FOUND (u101)` - Land parcel not found or inactive
- `ERR_LAND_ALREADY_EXISTS (u102)` - Land already registered
- `ERR_INVALID_MEASUREMENT (u103)` - Invalid measurement data
- `ERR_MEASUREMENT_NOT_FOUND (u104)` - Measurement record not found
- `ERR_VERIFIER_NOT_FOUND (u105)` - Verifier not authorized
- `ERR_ALREADY_VERIFIED (u106)` - Measurement already verified
- `ERR_INSUFFICIENT_BALANCE (u107)` - Insufficient contract balance
- `ERR_INVALID_TIMEFRAME (u108)` - Invalid time period for calculation
- `ERR_REWARD_CALCULATION_FAILED (u109)` - Reward calculation error
- `ERR_INVALID_COORDINATES (u110)` - Invalid geographic coordinates

## Deployment Requirements

### Prerequisites
- Stacks blockchain network access
- STX tokens for contract deployment and transactions
- Clarinet development environment (recommended for testing)

### Configuration
1. Deploy the contract to Stacks blockchain
2. Authorize initial verifiers using `authorize-verifier`
3. Fund the contract using `fund-contract` for reward distribution
4. Begin land registration and measurement recording

## Best Practices

### For Landowners
- Record regular measurements for consistent tracking
- Use standardized measurement methods
- Maintain accurate land boundaries and coordinates
- Keep detailed records of land management practices

### For Verifiers
- Ensure independent verification of all measurements
- Use consistent verification standards
- Maintain detailed verification records
- Report any suspicious or fraudulent measurements

### For Contract Administrators
- Regularly monitor contract balance for reward distribution
- Implement robust verifier vetting process
- Monitor for unusual activity patterns
- Maintain backup verification procedures