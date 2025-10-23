;; Property Deed Registry Smart Contract
;; A decentralized registry system for recording and tracking real estate property ownership
;; Enables secure deed registration, ownership transfers, and maintains complete transfer history
;; Built on Stacks blockchain for immutable property records

;; Error codes for contract operations
(define-constant ERR-UNAUTHORIZED-ACCESS (err u1))
(define-constant ERR-DEED-NOT-FOUND (err u2))
(define-constant ERR-DEED-ALREADY-EXISTS (err u3))
(define-constant ERR-CALLER-NOT-OWNER (err u4))
(define-constant ERR-TRANSFER-FAILED (err u5))
(define-constant ERR-DEED-SUSPENDED (err u6))
(define-constant ERR-INVALID-STATUS-CHANGE (err u7))
(define-constant ERR-INVALID-INPUT (err u8))
(define-constant ERR-INVALID-PRINCIPAL (err u9))
(define-constant ERR-ESCROW-EXISTS (err u10))
(define-constant ERR-NO-ESCROW (err u11))
(define-constant ERR-NOT-ESCROW-PARTY (err u12))
(define-constant ERR-ALREADY-APPROVED (err u13))
(define-constant ERR-VERIFICATION-EXISTS (err u14))
(define-constant ERR-NOT-AUTHORIZED-VERIFIER (err u15))

;; Contract configuration constants
(define-constant contract-deployer tx-sender)
(define-constant deed-status-active "active")
(define-constant deed-status-suspended "frozen")

;; Core deed information storage
;; Maps unique deed identifiers to property ownership details
(define-map property-deeds
    { property-deed-id: (string-utf8 36) }
    {
        current-owner: principal,
        property-description: (string-utf8 256),
        initial-registration-block: uint,
        deed-status: (string-ascii 6)
    }
)

;; Complete transfer history for each property deed
;; Stores chronological record of all ownership changes
(define-map transfer-records
    { property-deed-id: (string-utf8 36), transfer-sequence-number: uint }
    {
        former-owner: principal,
        incoming-owner: principal,
        transfer-block-height: uint,
        transfer-transaction-id: (buff 32)
    }
)

;; Tracks the current transfer count for each deed
;; Used to maintain sequential ordering of transfer history
(define-map transfer-sequence-tracker
    { property-deed-id: (string-utf8 36) }
    { latest-sequence-number: uint }
)

;; Escrow System for Secure Transfers
;; Stores pending transfer agreements requiring buyer approval
(define-map transfer-escrow
    { property-deed-id: (string-utf8 36) }
    {
        seller: principal,
        buyer: principal,
        price: uint,
        seller-approved: bool,
        buyer-approved: bool,
        created-at-block: uint
    }
)

;; Property Verification System
;; Allows authorized verifiers to certify property authenticity
(define-map property-verifications
    { property-deed-id: (string-utf8 36) }
    {
        verifier: principal,
        verification-date: uint,
        verification-notes: (string-utf8 256),
        is-verified: bool
    }
)

;; List of authorized verifiers (government officials, notaries, etc.)
(define-map authorized-verifiers
    { verifier: principal }
    { is-authorized: bool, authorized-at: uint }
)

;; Verifies that a deed exists in the registry
;; Returns ok(true) if deed exists, error otherwise
(define-private (check-deed-exists (property-deed-id (string-utf8 36)))
    (let
        (
            (deed-record (map-get? property-deeds { property-deed-id: property-deed-id }))
        )
        (if (is-some deed-record)
            (ok true)
            ERR-DEED-NOT-FOUND
        )
    )
)

;; Confirms caller is the current owner of the specified deed
;; Prevents unauthorized transfer attempts
(define-private (confirm-caller-ownership (property-deed-id (string-utf8 36)) (caller-address principal))
    (let
        (
            (deed-record (unwrap! (map-get? property-deeds { property-deed-id: property-deed-id }) ERR-DEED-NOT-FOUND))
        )
        (if (is-eq (get current-owner deed-record) caller-address)
            (ok true)
            ERR-CALLER-NOT-OWNER
        )
    )
)

;; Verifies that a deed is not suspended before allowing operations
;; Returns ok(true) if deed is active, error if suspended
(define-private (verify-deed-not-suspended (property-deed-id (string-utf8 36)))
    (let
        (
            (deed-record (unwrap! (map-get? property-deeds { property-deed-id: property-deed-id }) ERR-DEED-NOT-FOUND))
            (current-status (get deed-status deed-record))
        )
        (if (is-eq current-status deed-status-suspended)
            ERR-DEED-SUSPENDED
            (ok true)
        )
    )
)

;; Logs ownership transfer in the historical record
;; Creates immutable audit trail of all deed transfers
(define-private (log-ownership-change
    (property-deed-id (string-utf8 36))
    (outgoing-owner principal)
    (incoming-owner principal)
    (transaction-identifier (buff 32)))
    (let
        (
            (sequence-data (default-to { latest-sequence-number: u0 }
                (map-get? transfer-sequence-tracker { property-deed-id: property-deed-id })))
            (next-sequence-number (+ (get latest-sequence-number sequence-data) u1))
        )
        (begin
            (map-set transfer-records
                { property-deed-id: property-deed-id, transfer-sequence-number: next-sequence-number }
                {
                    former-owner: outgoing-owner,
                    incoming-owner: incoming-owner,
                    transfer-block-height: block-height,
                    transfer-transaction-id: transaction-identifier
                }
            )
            (map-set transfer-sequence-tracker
                { property-deed-id: property-deed-id }
                { latest-sequence-number: next-sequence-number }
            )
            (ok next-sequence-number)
        )
    )
)

;; Registers a new property deed in the blockchain registry
;; Creates initial ownership record and marks deed as active
(define-public (register-property-deed 
    (property-deed-id (string-utf8 36))
    (property-description (string-utf8 256)))
    (let
        (
            (registering-party tx-sender)
            (deed-already-registered (is-some (map-get? property-deeds { property-deed-id: property-deed-id })))
        )
        ;; Validate inputs using asserts
        (asserts! (> (len property-deed-id) u0) ERR-INVALID-INPUT)
        (asserts! (> (len property-description) u0) ERR-INVALID-INPUT)
        (asserts! (not deed-already-registered) ERR-DEED-ALREADY-EXISTS)
        (begin
            (map-set property-deeds
                { property-deed-id: property-deed-id }
                {
                    current-owner: registering-party,
                    property-description: property-description,
                    initial-registration-block: block-height,
                    deed-status: deed-status-active
                }
            )
            (log-ownership-change property-deed-id contract-deployer registering-party (hash160 1))
        )
    )
)

;; Transfers property deed ownership to a new owner
;; Validates current ownership before executing transfer
;; Creates permanent record of the ownership change
(define-public (execute-deed-transfer
    (property-deed-id (string-utf8 36))
    (incoming-owner principal))
    (let
        (
            (caller-address tx-sender)
            (current-deed-data (unwrap! (map-get? property-deeds { property-deed-id: property-deed-id }) ERR-DEED-NOT-FOUND))
            (current-status (get deed-status current-deed-data))
        )
        ;; Validate inputs using asserts
        (asserts! (> (len property-deed-id) u0) ERR-INVALID-INPUT)
        (asserts! (not (is-eq current-status deed-status-suspended)) ERR-DEED-SUSPENDED)
        (asserts! (is-eq (get current-owner current-deed-data) caller-address) ERR-CALLER-NOT-OWNER)
        (asserts! (not (is-eq incoming-owner contract-deployer)) ERR-INVALID-PRINCIPAL)
        (begin
            (map-set property-deeds
                { property-deed-id: property-deed-id }
                (merge current-deed-data { current-owner: incoming-owner })
            )
            (log-ownership-change 
                property-deed-id 
                caller-address 
                incoming-owner 
                (hash160 block-height)
            )
        )
    )
)

;; Suspends or reactivates a property deed
;; Allows current owner to temporarily freeze deed transfers (e.g., during disputes)
;; Only the current owner can change the deed status
(define-public (toggle-deed-suspension
    (property-deed-id (string-utf8 36))
    (should-suspend bool))
    (let
        (
            (caller-address tx-sender)
            (current-deed-data (unwrap! (map-get? property-deeds { property-deed-id: property-deed-id }) ERR-DEED-NOT-FOUND))
            (new-status (if should-suspend deed-status-suspended deed-status-active))
            (current-status (get deed-status current-deed-data))
        )
        ;; Validate inputs using asserts
        (asserts! (> (len property-deed-id) u0) ERR-INVALID-INPUT)
        (asserts! (is-eq (get current-owner current-deed-data) caller-address) ERR-CALLER-NOT-OWNER)
        (asserts! (not (is-eq current-status new-status)) ERR-INVALID-STATUS-CHANGE)
        (begin
            (map-set property-deeds
                { property-deed-id: property-deed-id }
                (merge current-deed-data { deed-status: new-status })
            )
            (ok true)
        )
    )
)

;; ESCROW SYSTEM
;; Creates an escrow agreement for a property transfer
;; Both seller and buyer must approve before transfer completes
(define-public (create-transfer-escrow
    (property-deed-id (string-utf8 36))
    (buyer principal)
    (price uint))
    (let
        (
            (caller-address tx-sender)
            (current-deed-data (unwrap! (map-get? property-deeds { property-deed-id: property-deed-id }) ERR-DEED-NOT-FOUND))
            (existing-escrow (map-get? transfer-escrow { property-deed-id: property-deed-id }))
        )
        ;; Validate inputs
        (asserts! (> (len property-deed-id) u0) ERR-INVALID-INPUT)
        (asserts! (is-eq (get current-owner current-deed-data) caller-address) ERR-CALLER-NOT-OWNER)
        (asserts! (not (is-eq buyer contract-deployer)) ERR-INVALID-PRINCIPAL)
        (asserts! (is-none existing-escrow) ERR-ESCROW-EXISTS)
        (asserts! (> price u0) ERR-INVALID-INPUT)
        (begin
            (map-set transfer-escrow
                { property-deed-id: property-deed-id }
                {
                    seller: caller-address,
                    buyer: buyer,
                    price: price,
                    seller-approved: true,
                    buyer-approved: false,
                    created-at-block: block-height
                }
            )
            (ok true)
        )
    )
)

;; Approves an escrow agreement by the buyer
;; When both parties approve, the transfer executes automatically
(define-public (approve-escrow-transfer
    (property-deed-id (string-utf8 36)))
    (let
        (
            (caller-address tx-sender)
            (escrow-data (unwrap! (map-get? transfer-escrow { property-deed-id: property-deed-id }) ERR-NO-ESCROW))
            (current-deed-data (unwrap! (map-get? property-deeds { property-deed-id: property-deed-id }) ERR-DEED-NOT-FOUND))
        )
        ;; Validate
        (asserts! (> (len property-deed-id) u0) ERR-INVALID-INPUT)
        (asserts! (is-eq caller-address (get buyer escrow-data)) ERR-NOT-ESCROW-PARTY)
        (asserts! (not (get buyer-approved escrow-data)) ERR-ALREADY-APPROVED)
        (begin
            ;; Mark buyer as approved
            (map-set transfer-escrow
                { property-deed-id: property-deed-id }
                (merge escrow-data { buyer-approved: true })
            )
            ;; Execute transfer since both parties approved
            (map-set property-deeds
                { property-deed-id: property-deed-id }
                (merge current-deed-data { current-owner: (get buyer escrow-data) })
            )
            ;; Log the transfer and clean up escrow
            (let
                (
                    (transfer-result (log-ownership-change 
                        property-deed-id 
                        (get seller escrow-data)
                        (get buyer escrow-data)
                        (hash160 block-height)
                    ))
                )
                (map-delete transfer-escrow { property-deed-id: property-deed-id })
                (ok true)
            )
        )
    )
)

;; Cancels an escrow agreement
;; Can be cancelled by either seller or buyer before both approve
(define-public (cancel-escrow
    (property-deed-id (string-utf8 36)))
    (let
        (
            (caller-address tx-sender)
            (escrow-data (unwrap! (map-get? transfer-escrow { property-deed-id: property-deed-id }) ERR-NO-ESCROW))
        )
        ;; Validate
        (asserts! (> (len property-deed-id) u0) ERR-INVALID-INPUT)
        (asserts! (or (is-eq caller-address (get seller escrow-data)) 
                     (is-eq caller-address (get buyer escrow-data))) 
                 ERR-NOT-ESCROW-PARTY)
        (begin
            (map-delete transfer-escrow { property-deed-id: property-deed-id })
            (ok true)
        )
    )
)

;; PROPERTY VERIFICATION SYSTEM
;; Authorizes a verifier (government official, notary, etc.)
;; Only contract deployer can authorize verifiers
(define-public (authorize-verifier (verifier principal))
    (begin
        (asserts! (is-eq tx-sender contract-deployer) ERR-UNAUTHORIZED-ACCESS)
        (asserts! (not (is-eq verifier contract-deployer)) ERR-INVALID-PRINCIPAL)
        (map-set authorized-verifiers
            { verifier: verifier }
            { is-authorized: true, authorized-at: block-height }
        )
        (ok true)
    )
)

;; Revokes verifier authorization
;; Only contract deployer can revoke verifiers
(define-public (revoke-verifier (verifier principal))
    (begin
        (asserts! (is-eq tx-sender contract-deployer) ERR-UNAUTHORIZED-ACCESS)
        (asserts! (not (is-eq verifier contract-deployer)) ERR-INVALID-PRINCIPAL)
        (map-delete authorized-verifiers { verifier: verifier })
        (ok true)
    )
)

;; Verifies a property deed
;; Only authorized verifiers can verify properties
;; Creates official verification record on blockchain
(define-public (verify-property
    (property-deed-id (string-utf8 36))
    (verification-notes (string-utf8 256)))
    (let
        (
            (caller-address tx-sender)
            (verifier-status (map-get? authorized-verifiers { verifier: caller-address }))
            (existing-verification (map-get? property-verifications { property-deed-id: property-deed-id }))
        )
        ;; Validate
        (asserts! (> (len property-deed-id) u0) ERR-INVALID-INPUT)
        (asserts! (> (len verification-notes) u0) ERR-INVALID-INPUT)
        (try! (check-deed-exists property-deed-id))
        (asserts! (is-some verifier-status) ERR-NOT-AUTHORIZED-VERIFIER)
        (asserts! (get is-authorized (unwrap! verifier-status ERR-NOT-AUTHORIZED-VERIFIER)) ERR-NOT-AUTHORIZED-VERIFIER)
        (begin
            (map-set property-verifications
                { property-deed-id: property-deed-id }
                {
                    verifier: caller-address,
                    verification-date: block-height,
                    verification-notes: verification-notes,
                    is-verified: true
                }
            )
            (ok true)
        )
    )
)

;; Removes property verification
;; Only the original verifier or contract deployer can remove verification
(define-public (remove-verification
    (property-deed-id (string-utf8 36)))
    (let
        (
            (caller-address tx-sender)
            (verification-data (unwrap! (map-get? property-verifications { property-deed-id: property-deed-id }) ERR-DEED-NOT-FOUND))
        )
        ;; Validate
        (asserts! (> (len property-deed-id) u0) ERR-INVALID-INPUT)
        (asserts! (or (is-eq caller-address (get verifier verification-data))
                     (is-eq caller-address contract-deployer))
                 ERR-UNAUTHORIZED-ACCESS)
        (begin
            (map-delete property-verifications { property-deed-id: property-deed-id })
            (ok true)
        )
    )
)

;; Retrieves complete deed information including owner and status
;; Provides comprehensive property details in a single query
(define-read-only (fetch-complete-deed-info (property-deed-id (string-utf8 36)))
    (let
        (
            (deed-record (unwrap! (map-get? property-deeds { property-deed-id: property-deed-id }) ERR-DEED-NOT-FOUND))
        )
        (ok {
            property-deed-id: property-deed-id,
            current-owner: (get current-owner deed-record),
            property-description: (get property-description deed-record),
            initial-registration-block: (get initial-registration-block deed-record),
            deed-status: (get deed-status deed-record)
        })
    )
)

;; Retrieves the current owner of a property deed
(define-read-only (lookup-deed-owner (property-deed-id (string-utf8 36)))
    (let
        (
            (deed-record (map-get? property-deeds { property-deed-id: property-deed-id }))
        )
        (ok (get current-owner (unwrap! deed-record ERR-DEED-NOT-FOUND)))
    )
)

;; Retrieves ownership information for multiple deeds in a single call
;; Efficient batch query for checking ownership across multiple properties
(define-read-only (batch-lookup-deed-owners
    (deed-id-one (string-utf8 36))
    (deed-id-two (string-utf8 36))
    (deed-id-three (string-utf8 36)))
    (let
        (
            (deed-one (map-get? property-deeds { property-deed-id: deed-id-one }))
            (deed-two (map-get? property-deeds { property-deed-id: deed-id-two }))
            (deed-three (map-get? property-deeds { property-deed-id: deed-id-three }))
        )
        (ok {
            first-deed-owner: (if (is-some deed-one) 
                (some (get current-owner (unwrap-panic deed-one))) 
                none),
            second-deed-owner: (if (is-some deed-two) 
                (some (get current-owner (unwrap-panic deed-two))) 
                none),
            third-deed-owner: (if (is-some deed-three) 
                (some (get current-owner (unwrap-panic deed-three))) 
                none)
        })
    )
)

;; Retrieves complete transfer history for a property deed
(define-read-only (fetch-transfer-history (property-deed-id (string-utf8 36)))
    (let
        (
            (deed-exists-check (try! (check-deed-exists property-deed-id)))
            (sequence-tracker-data (unwrap! 
                (map-get? transfer-sequence-tracker { property-deed-id: property-deed-id })
                ERR-DEED-NOT-FOUND))
            (most-recent-sequence (get latest-sequence-number sequence-tracker-data))
        )
        (ok {
            property-deed-id: property-deed-id,
            total-transfer-count: most-recent-sequence,
            most-recent-transfer: (map-get? transfer-records 
                { property-deed-id: property-deed-id, transfer-sequence-number: most-recent-sequence })
        })
    )
)

;; Checks the current status of a property deed
(define-read-only (check-deed-status (property-deed-id (string-utf8 36)))
    (let
        (
            (deed-record (map-get? property-deeds { property-deed-id: property-deed-id }))
        )
        (if (is-some deed-record)
            (ok (get deed-status (unwrap! deed-record ERR-DEED-NOT-FOUND)))
            ERR-DEED-NOT-FOUND
        )
    )
)

;; Retrieves escrow details for a property
(define-read-only (get-escrow-details (property-deed-id (string-utf8 36)))
    (let
        (
            (escrow-data (map-get? transfer-escrow { property-deed-id: property-deed-id }))
        )
        (if (is-some escrow-data)
            (ok escrow-data)
            ERR-NO-ESCROW
        )
    )
)

;; Checks if a property is verified
(define-read-only (get-verification-status (property-deed-id (string-utf8 36)))
    (let
        (
            (verification-data (map-get? property-verifications { property-deed-id: property-deed-id }))
        )
        (if (is-some verification-data)
            (ok verification-data)
            (ok none)
        )
    )
)

;; Checks if an address is an authorized verifier
(define-read-only (is-authorized-verifier (verifier principal))
    (let
        (
            (verifier-data (map-get? authorized-verifiers { verifier: verifier }))
        )
        (if (is-some verifier-data)
            (ok (get is-authorized (unwrap! verifier-data ERR-NOT-AUTHORIZED-VERIFIER)))
            (ok false)
        )
    )
)