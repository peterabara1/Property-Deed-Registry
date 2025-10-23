# Property Deed Registry Smart Contract

## Overview

A decentralized property deed registry system built on the Stacks blockchain that enables secure registration, transfer, and verification of real estate property ownership. This smart contract provides an immutable record of property ownership with complete transfer history, escrow functionality, and an official verification system.

## Features

### Core Functionality
- **Property Deed Registration**: Register new property deeds with unique identifiers and descriptions
- **Ownership Transfer**: Execute secure transfers of property ownership between parties
- **Transfer History**: Maintain complete, immutable records of all ownership changes
- **Deed Status Management**: Suspend or reactivate property deeds (for disputes or legal holds)

### Escrow System
- **Secure Transfers**: Create escrow agreements requiring approval from both buyer and seller
- **Dual Authorization**: Transfers only execute when both parties approve
- **Cancellation**: Either party can cancel escrow before completion
- **Price Tracking**: Record agreed-upon prices within escrow agreements

### Property Verification System
- **Authorized Verifiers**: Contract deployer can authorize official verifiers (government officials, notaries)
- **Verification Records**: Create blockchain-based verification records with notes
- **Verification Management**: Remove or update verification status as needed
- **Verifier Authorization**: Add or revoke verifier permissions

## Contract Architecture

### Data Structures

#### Property Deeds Map
Stores core property information:
- Current owner (principal)
- Property description (up to 256 characters)
- Initial registration block height
- Deed status (active or frozen)

#### Transfer Records Map
Maintains complete transfer history:
- Former owner
- Incoming owner
- Transfer block height
- Transaction identifier

#### Transfer Escrow Map
Manages pending transfers:
- Seller and buyer principals
- Agreed price
- Approval status for both parties
- Creation block height

#### Property Verifications Map
Tracks official verifications:
- Verifier principal
- Verification date
- Verification notes
- Verification status

## Public Functions

### Property Management

#### register-property-deed
```clarity
(register-property-deed (property-deed-id (string-utf8 36)) (property-description (string-utf8 256)))
```
Registers a new property deed in the registry. The caller becomes the initial owner.

**Parameters:**
- `property-deed-id`: Unique identifier for the property (max 36 characters)
- `property-description`: Description of the property (max 256 characters)

**Returns:** Transfer sequence number on success

**Errors:**
- ERR-INVALID-INPUT: Empty deed ID or description
- ERR-DEED-ALREADY-EXISTS: Deed ID already registered

#### execute-deed-transfer
```clarity
(execute-deed-transfer (property-deed-id (string-utf8 36)) (incoming-owner principal))
```
Transfers ownership of a property deed to a new owner. Only the current owner can execute.

**Parameters:**
- `property-deed-id`: The deed to transfer
- `incoming-owner`: Principal receiving ownership

**Returns:** Transfer sequence number on success

**Errors:**
- ERR-DEED-NOT-FOUND: Deed doesn't exist
- ERR-CALLER-NOT-OWNER: Caller is not current owner
- ERR-DEED-SUSPENDED: Deed is frozen
- ERR-INVALID-PRINCIPAL: Cannot transfer to contract deployer

#### toggle-deed-suspension
```clarity
(toggle-deed-suspension (property-deed-id (string-utf8 36)) (should-suspend bool))
```
Suspends or reactivates a property deed. Only the current owner can change status.

**Parameters:**
- `property-deed-id`: The deed to modify
- `should-suspend`: true to suspend, false to reactivate

**Returns:** true on success

**Errors:**
- ERR-DEED-NOT-FOUND: Deed doesn't exist
- ERR-CALLER-NOT-OWNER: Caller is not current owner
- ERR-INVALID-STATUS-CHANGE: Status is already set to requested state

### Escrow Functions

#### create-transfer-escrow
```clarity
(create-transfer-escrow (property-deed-id (string-utf8 36)) (buyer principal) (price uint))
```
Creates an escrow agreement for a property transfer. Seller approval is automatic.

**Parameters:**
- `property-deed-id`: The deed to transfer
- `buyer`: Principal of the buyer
- `price`: Agreed purchase price

**Returns:** true on success

**Errors:**
- ERR-CALLER-NOT-OWNER: Caller is not current owner
- ERR-ESCROW-EXISTS: Escrow already exists for this deed
- ERR-INVALID-PRINCIPAL: Cannot transfer to contract deployer
- ERR-INVALID-INPUT: Price must be greater than zero

#### approve-escrow-transfer
```clarity
(approve-escrow-transfer (property-deed-id (string-utf8 36)))
```
Buyer approves the escrow, triggering automatic transfer execution.

**Parameters:**
- `property-deed-id`: The deed in escrow

**Returns:** true on success (transfer completes automatically)

**Errors:**
- ERR-NO-ESCROW: No escrow exists for this deed
- ERR-NOT-ESCROW-PARTY: Caller is not the buyer
- ERR-ALREADY-APPROVED: Buyer already approved

#### cancel-escrow
```clarity
(cancel-escrow (property-deed-id (string-utf8 36)))
```
Cancels an escrow agreement. Either party can cancel before completion.

**Parameters:**
- `property-deed-id`: The deed in escrow

**Returns:** true on success

**Errors:**
- ERR-NO-ESCROW: No escrow exists
- ERR-NOT-ESCROW-PARTY: Caller is neither buyer nor seller

### Verification Functions

#### authorize-verifier
```clarity
(authorize-verifier (verifier principal))
```
Authorizes a principal to verify properties. Only contract deployer can authorize.

**Parameters:**
- `verifier`: Principal to authorize

**Returns:** true on success

**Errors:**
- ERR-UNAUTHORIZED-ACCESS: Caller is not contract deployer
- ERR-INVALID-PRINCIPAL: Cannot authorize contract deployer

#### revoke-verifier
```clarity
(revoke-verifier (verifier principal))
```
Revokes verifier authorization. Only contract deployer can revoke.

**Parameters:**
- `verifier`: Principal to revoke

**Returns:** true on success

**Errors:**
- ERR-UNAUTHORIZED-ACCESS: Caller is not contract deployer
- ERR-INVALID-PRINCIPAL: Cannot revoke contract deployer

#### verify-property
```clarity
(verify-property (property-deed-id (string-utf8 36)) (verification-notes (string-utf8 256)))
```
Creates an official verification record for a property. Only authorized verifiers can verify.

**Parameters:**
- `property-deed-id`: The deed to verify
- `verification-notes`: Notes about the verification (max 256 characters)

**Returns:** true on success

**Errors:**
- ERR-DEED-NOT-FOUND: Deed doesn't exist
- ERR-NOT-AUTHORIZED-VERIFIER: Caller is not an authorized verifier
- ERR-INVALID-INPUT: Empty deed ID or notes

#### remove-verification
```clarity
(remove-verification (property-deed-id (string-utf8 36)))
```
Removes verification from a property. Only the original verifier or contract deployer can remove.

**Parameters:**
- `property-deed-id`: The deed to unverify

**Returns:** true on success

**Errors:**
- ERR-DEED-NOT-FOUND: Deed doesn't exist or not verified
- ERR-UNAUTHORIZED-ACCESS: Caller is neither verifier nor deployer

## Read-Only Functions

### fetch-complete-deed-info
```clarity
(fetch-complete-deed-info (property-deed-id (string-utf8 36)))
```
Retrieves all information about a property deed.

**Returns:** Deed details including owner, description, registration block, and status

### lookup-deed-owner
```clarity
(lookup-deed-owner (property-deed-id (string-utf8 36)))
```
Returns the current owner of a property deed.

### batch-lookup-deed-owners
```clarity
(batch-lookup-deed-owners (deed-id-one (string-utf8 36)) (deed-id-two (string-utf8 36)) (deed-id-three (string-utf8 36)))
```
Retrieves owners of up to three properties in a single call.

### fetch-transfer-history
```clarity
(fetch-transfer-history (property-deed-id (string-utf8 36)))
```
Returns complete transfer history including total transfer count and most recent transfer details.

### check-deed-status
```clarity
(check-deed-status (property-deed-id (string-utf8 36)))
```
Returns the current status of a deed (active or frozen).

### get-escrow-details
```clarity
(get-escrow-details (property-deed-id (string-utf8 36)))
```
Returns escrow information if an escrow exists for the property.

### get-verification-status
```clarity
(get-verification-status (property-deed-id (string-utf8 36)))
```
Returns verification details if the property is verified.

### is-authorized-verifier
```clarity
(is-authorized-verifier (verifier principal))
```
Checks if a principal is an authorized verifier.

## Error Codes

| Code | Constant | Description |
|------|----------|-------------|
| u1 | ERR-UNAUTHORIZED-ACCESS | Caller lacks required permissions |
| u2 | ERR-DEED-NOT-FOUND | Deed ID does not exist |
| u3 | ERR-DEED-ALREADY-EXISTS | Deed ID already registered |
| u4 | ERR-CALLER-NOT-OWNER | Caller is not the current owner |
| u5 | ERR-TRANSFER-FAILED | Transfer operation failed |
| u6 | ERR-DEED-SUSPENDED | Deed is currently suspended |
| u7 | ERR-INVALID-STATUS-CHANGE | Invalid status transition |
| u8 | ERR-INVALID-INPUT | Input validation failed |
| u9 | ERR-INVALID-PRINCIPAL | Invalid principal address |
| u10 | ERR-ESCROW-EXISTS | Escrow already exists |
| u11 | ERR-NO-ESCROW | No escrow found |
| u12 | ERR-NOT-ESCROW-PARTY | Caller not part of escrow |
| u13 | ERR-ALREADY-APPROVED | Already approved |
| u14 | ERR-VERIFICATION-EXISTS | Verification already exists |
| u15 | ERR-NOT-AUTHORIZED-VERIFIER | Not an authorized verifier |

## Usage Examples

### Registering a Property
```clarity
(contract-call? .property-deed-registry register-property-deed 
    u"deed-12345-abcde-67890" 
    u"123 Main Street, Residential Property, 2000 sq ft")
```

### Transferring Ownership
```clarity
(contract-call? .property-deed-registry execute-deed-transfer 
    u"deed-12345-abcde-67890" 
    'ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM)
```

### Creating an Escrow
```clarity
(contract-call? .property-deed-registry create-transfer-escrow 
    u"deed-12345-abcde-67890" 
    'ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM
    u500000)
```

### Approving Escrow (as buyer)
```clarity
(contract-call? .property-deed-registry approve-escrow-transfer 
    u"deed-12345-abcde-67890")
```

### Verifying a Property
```clarity
(contract-call? .property-deed-registry verify-property 
    u"deed-12345-abcde-67890" 
    u"Property verified by County Recorder Office. All documents authentic.")
```

## Security Considerations

1. **Ownership Validation**: All transfer operations validate caller ownership
2. **Status Checks**: Suspended deeds cannot be transferred
3. **Authorization**: Only authorized verifiers can create verification records
4. **Escrow Safety**: Dual authorization required for escrow transfers
5. **Immutable Records**: All transfer history is permanently recorded
6. **Principal Validation**: Contract deployer cannot receive transferred deeds