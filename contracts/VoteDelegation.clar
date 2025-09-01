;; title: VoteDelegation
;; version: 1.0.0
;; summary: Vote Delegation and Proxy System for Electnode
;; description: Allows voters to delegate their voting power to trusted representatives

(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u200))
(define-constant ERR_INVALID_DELEGATION (err u201))
(define-constant ERR_ALREADY_DELEGATED (err u202))
(define-constant ERR_NOT_DELEGATED (err u203))
(define-constant ERR_SELF_DELEGATION (err u204))
(define-constant ERR_CIRCULAR_DELEGATION (err u205))
(define-constant ERR_DELEGATION_LIMIT_REACHED (err u206))
(define-constant ERR_DELEGATE_NOT_FOUND (err u207))
(define-constant ERR_INSUFFICIENT_REPUTATION (err u208))
(define-constant ERR_EVENT_NOT_FOUND (err u209))
(define-constant ERR_INVALID_TIMELOCK (err u210))

(define-data-var delegation-counter uint u0)
(define-data-var max-delegations-per-delegate uint u50)
(define-data-var min-delegate-reputation uint u10)
(define-data-var delegation-fee uint u100000)

;; Store delegation relationships
(define-map delegations
  { delegator: principal, event-id: uint }
  { 
    delegate: principal, 
    delegation-id: uint,
    created-block: uint,
    expires-block: uint,
    voting-weight: uint,
    active: bool
  }
)

;; Global delegation (applies to all future events)
(define-map global-delegations
  principal
  { 
    delegate: principal,
    delegation-id: uint, 
    created-block: uint,
    expires-block: uint,
    active: bool
  }
)

;; Track delegations received by each delegate
(define-map delegate-registry
  principal
  {
    total-delegations: uint,
    reputation-score: uint,
    successful-votes: uint,
    failed-votes: uint,
    registration-block: uint,
    bio: (string-ascii 200),
    verified: bool
  }
)

;; Track delegation chains to prevent circular delegations
(define-map delegation-chains
  { delegator: principal, delegate: principal }
  bool
)

;; Store delegation history for transparency
(define-map delegation-history
  uint
  {
    delegator: principal,
    delegate: principal,
    event-id: (optional uint),
    action: (string-ascii 20),
    block-height: uint,
    voting-weight: uint
  }
)

;; Emergency revocations
(define-map emergency-revocations
  { delegator: principal, delegation-id: uint }
  { revoked-block: uint, reason: (string-ascii 100) }
)

;; Register as a delegate with bio and reputation building
(define-public (register-as-delegate (bio (string-ascii 200)))
  (begin
    (map-set delegate-registry tx-sender {
      total-delegations: u0,
      reputation-score: u1,
      successful-votes: u0,
      failed-votes: u0,
      registration-block: stacks-block-height,
      bio: bio,
      verified: false
    })
    (ok true)
  )
)

;; Create event-specific delegation with timelock and weight
(define-public (delegate-vote-power 
  (delegate principal) 
  (event-id uint) 
  (duration-blocks uint)
  (voting-weight uint)
)
  (let 
    (
      (delegation-id (+ (var-get delegation-counter) u1))
      (expires-block (+ stacks-block-height duration-blocks))
      (delegate-info (map-get? delegate-registry delegate))
      (existing-delegation (map-get? delegations { delegator: tx-sender, event-id: event-id }))
    )
    ;; Validation checks
    (asserts! (not (is-eq tx-sender delegate)) ERR_SELF_DELEGATION)
    (asserts! (is-none existing-delegation) ERR_ALREADY_DELEGATED)
    (asserts! (is-some delegate-info) ERR_DELEGATE_NOT_FOUND)
    (asserts! (>= (get reputation-score (unwrap! delegate-info ERR_DELEGATE_NOT_FOUND)) 
                  (var-get min-delegate-reputation)) ERR_INSUFFICIENT_REPUTATION)
    (asserts! (< (get total-delegations (unwrap! delegate-info ERR_DELEGATE_NOT_FOUND)) 
                 (var-get max-delegations-per-delegate)) ERR_DELEGATION_LIMIT_REACHED)
    (asserts! (> duration-blocks u0) ERR_INVALID_TIMELOCK)
    (asserts! (and (>= voting-weight u1) (<= voting-weight u10)) ERR_INVALID_DELEGATION)
    
    ;; Check for circular delegation
    (asserts! (not (default-to false (map-get? delegation-chains { delegator: delegate, delegate: tx-sender }))) 
              ERR_CIRCULAR_DELEGATION)
    
    ;; Charge delegation fee
    (try! (stx-transfer? (var-get delegation-fee) tx-sender CONTRACT_OWNER))
    
    ;; Create delegation
    (map-set delegations { delegator: tx-sender, event-id: event-id } {
      delegate: delegate,
      delegation-id: delegation-id,
      created-block: stacks-block-height,
      expires-block: expires-block,
      voting-weight: voting-weight,
      active: true
    })
    
    ;; Update delegate registry
    (map-set delegate-registry delegate 
      (merge (unwrap! delegate-info ERR_DELEGATE_NOT_FOUND) 
             { total-delegations: (+ (get total-delegations (unwrap! delegate-info ERR_DELEGATE_NOT_FOUND)) u1) }))
    
    ;; Track delegation chain
    (map-set delegation-chains { delegator: tx-sender, delegate: delegate } true)
    
    ;; Record in history
    (map-set delegation-history delegation-id {
      delegator: tx-sender,
      delegate: delegate,
      event-id: (some event-id),
      action: "DELEGATE",
      block-height: stacks-block-height,
      voting-weight: voting-weight
    })
    
    (var-set delegation-counter delegation-id)
    (ok delegation-id)
  )
)

;; Create global delegation for all future events
(define-public (delegate-global-vote-power 
  (delegate principal) 
  (duration-blocks uint)
)
  (let 
    (
      (delegation-id (+ (var-get delegation-counter) u1))
      (expires-block (+ stacks-block-height duration-blocks))
      (delegate-info (map-get? delegate-registry delegate))
      (existing-global (map-get? global-delegations tx-sender))
    )
    ;; Validation checks
    (asserts! (not (is-eq tx-sender delegate)) ERR_SELF_DELEGATION)
    (asserts! (is-none existing-global) ERR_ALREADY_DELEGATED)
    (asserts! (is-some delegate-info) ERR_DELEGATE_NOT_FOUND)
    (asserts! (>= (get reputation-score (unwrap! delegate-info ERR_DELEGATE_NOT_FOUND)) 
                  (var-get min-delegate-reputation)) ERR_INSUFFICIENT_REPUTATION)
    (asserts! (> duration-blocks u0) ERR_INVALID_TIMELOCK)
    
    ;; Check for circular delegation
    (asserts! (not (default-to false (map-get? delegation-chains { delegator: delegate, delegate: tx-sender }))) 
              ERR_CIRCULAR_DELEGATION)
    
    ;; Charge higher fee for global delegation
    (try! (stx-transfer? (* (var-get delegation-fee) u3) tx-sender CONTRACT_OWNER))
    
    ;; Create global delegation
    (map-set global-delegations tx-sender {
      delegate: delegate,
      delegation-id: delegation-id,
      created-block: stacks-block-height,
      expires-block: expires-block,
      active: true
    })
    
    ;; Update delegate registry
    (map-set delegate-registry delegate 
      (merge (unwrap! delegate-info ERR_DELEGATE_NOT_FOUND) 
             { total-delegations: (+ (get total-delegations (unwrap! delegate-info ERR_DELEGATE_NOT_FOUND)) u1) }))
    
    ;; Track delegation chain
    (map-set delegation-chains { delegator: tx-sender, delegate: delegate } true)
    
    ;; Record in history
    (map-set delegation-history delegation-id {
      delegator: tx-sender,
      delegate: delegate,
      event-id: none,
      action: "GLOBAL_DELEGATE",
      block-height: stacks-block-height,
      voting-weight: u1
    })
    
    (var-set delegation-counter delegation-id)
    (ok delegation-id)
  )
)

;; Revoke event-specific delegation
(define-public (revoke-delegation (event-id uint))
  (let 
    (
      (delegation (unwrap! (map-get? delegations { delegator: tx-sender, event-id: event-id }) ERR_NOT_DELEGATED))
      (delegate (get delegate delegation))
      (delegate-info (unwrap! (map-get? delegate-registry delegate) ERR_DELEGATE_NOT_FOUND))
    )
    ;; Mark delegation as inactive
    (map-set delegations { delegator: tx-sender, event-id: event-id }
      (merge delegation { active: false }))
    
    ;; Update delegate registry
    (map-set delegate-registry delegate 
      (merge delegate-info 
             { total-delegations: (- (get total-delegations delegate-info) u1) }))
    
    ;; Remove delegation chain
    (map-delete delegation-chains { delegator: tx-sender, delegate: delegate })
    
    ;; Record revocation in history
    (map-set delegation-history (+ (var-get delegation-counter) u1) {
      delegator: tx-sender,
      delegate: delegate,
      event-id: (some event-id),
      action: "REVOKE",
      block-height: stacks-block-height,
      voting-weight: (get voting-weight delegation)
    })
    
    (var-set delegation-counter (+ (var-get delegation-counter) u1))
    (ok true)
  )
)

;; Revoke global delegation
(define-public (revoke-global-delegation)
  (let 
    (
      (delegation (unwrap! (map-get? global-delegations tx-sender) ERR_NOT_DELEGATED))
      (delegate (get delegate delegation))
      (delegate-info (unwrap! (map-get? delegate-registry delegate) ERR_DELEGATE_NOT_FOUND))
    )
    ;; Mark global delegation as inactive
    (map-set global-delegations tx-sender
      (merge delegation { active: false }))
    
    ;; Update delegate registry
    (map-set delegate-registry delegate 
      (merge delegate-info 
             { total-delegations: (- (get total-delegations delegate-info) u1) }))
    
    ;; Remove delegation chain
    (map-delete delegation-chains { delegator: tx-sender, delegate: delegate })
    
    ;; Record revocation in history
    (map-set delegation-history (+ (var-get delegation-counter) u1) {
      delegator: tx-sender,
      delegate: delegate,
      event-id: none,
      action: "REVOKE_GLOBAL",
      block-height: stacks-block-height,
      voting-weight: u1
    })
    
    (var-set delegation-counter (+ (var-get delegation-counter) u1))
    (ok true)
  )
)

;; Emergency revocation with reason (can be called by contract owner)
(define-public (emergency-revoke-delegation (delegator principal) (delegation-id uint) (reason (string-ascii 100)))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    
    (map-set emergency-revocations { delegator: delegator, delegation-id: delegation-id } {
      revoked-block: stacks-block-height,
      reason: reason
    })
    
    ;; Record emergency action in history
    (map-set delegation-history (+ (var-get delegation-counter) u1) {
      delegator: delegator,
      delegate: CONTRACT_OWNER,
      event-id: none,
      action: "EMERGENCY_REVOKE",
      block-height: stacks-block-height,
      voting-weight: u0
    })
    
    (var-set delegation-counter (+ (var-get delegation-counter) u1))
    (ok true)
  )
)

;; Update delegate reputation based on voting performance
(define-public (update-delegate-reputation (delegate principal) (successful-vote bool))
  (let ((delegate-info (unwrap! (map-get? delegate-registry delegate) ERR_DELEGATE_NOT_FOUND)))
    (if successful-vote
      (map-set delegate-registry delegate 
        (merge delegate-info {
          successful-votes: (+ (get successful-votes delegate-info) u1),
          reputation-score: (+ (get reputation-score delegate-info) u1)
        }))
      (map-set delegate-registry delegate 
        (merge delegate-info {
          failed-votes: (+ (get failed-votes delegate-info) u1),
          reputation-score: (if (> (get reputation-score delegate-info) u1) 
                             (- (get reputation-score delegate-info) u1) 
                             u1)
        }))
    )
    (ok true)
  )
)

;; Verify delegate (contract owner only)
(define-public (verify-delegate (delegate principal))
  (let ((delegate-info (unwrap! (map-get? delegate-registry delegate) ERR_DELEGATE_NOT_FOUND)))
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    
    (map-set delegate-registry delegate 
      (merge delegate-info { verified: true, reputation-score: (+ (get reputation-score delegate-info) u5) }))
    (ok true)
  )
)

;; Administrative functions
(define-public (set-delegation-parameters (max-delegations uint) (min-reputation uint) (fee uint))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (var-set max-delegations-per-delegate max-delegations)
    (var-set min-delegate-reputation min-reputation)
    (var-set delegation-fee fee)
    (ok true)
  )
)

;; Read-only functions
(define-read-only (get-delegation (delegator principal) (event-id uint))
  (map-get? delegations { delegator: delegator, event-id: event-id })
)

(define-read-only (get-global-delegation (delegator principal))
  (map-get? global-delegations delegator)
)

(define-read-only (get-delegate-info (delegate principal))
  (map-get? delegate-registry delegate)
)

(define-read-only (get-delegation-history (delegation-id uint))
  (map-get? delegation-history delegation-id)
)

(define-read-only (is-delegation-active (delegator principal) (event-id uint))
  (match (map-get? delegations { delegator: delegator, event-id: event-id })
    delegation (and 
      (get active delegation)
      (< stacks-block-height (get expires-block delegation))
    )
    false
  )
)

(define-read-only (get-effective-delegate (delegator principal) (event-id uint))
  (match (map-get? delegations { delegator: delegator, event-id: event-id })
    event-delegation (if (and (get active event-delegation) 
                            (< stacks-block-height (get expires-block event-delegation)))
                       (some (get delegate event-delegation))
                       (match (map-get? global-delegations delegator)
                         global-delegation (if (and (get active global-delegation)
                                                  (< stacks-block-height (get expires-block global-delegation)))
                                            (some (get delegate global-delegation))
                                            none)
                         none))
    (match (map-get? global-delegations delegator)
      global-delegation (if (and (get active global-delegation)
                               (< stacks-block-height (get expires-block global-delegation)))
                         (some (get delegate global-delegation))
                         none)
      none)
  )
)

(define-read-only (get-delegation-weight (delegator principal) (event-id uint))
  (match (map-get? delegations { delegator: delegator, event-id: event-id })
    delegation (if (and (get active delegation) 
                       (< stacks-block-height (get expires-block delegation)))
                 (get voting-weight delegation)
                 u1)
    u1
  )
)

(define-read-only (get-delegation-stats)
  {
    total-delegations: (var-get delegation-counter),
    max-delegations-per-delegate: (var-get max-delegations-per-delegate),
    min-delegate-reputation: (var-get min-delegate-reputation),
    delegation-fee: (var-get delegation-fee)
  }
)
