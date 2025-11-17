;; GrantGreen - Renewable Grant Token System
;; A decentralized grant management platform for eco-innovation proposals

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-unauthorized (err u102))
(define-constant err-already-voted (err u103))
(define-constant err-invalid-status (err u104))
(define-constant err-insufficient-funds (err u105))
(define-constant err-already-exists (err u106))
(define-constant err-invalid-amount (err u107))
(define-constant err-proposal-not-approved (err u108))
(define-constant err-milestone-not-found (err u109))
(define-constant err-milestone-completed (err u110))
(define-constant err-invalid-category (err u111))

;; Proposal status constants
(define-constant status-pending u1)
(define-constant status-active u2)
(define-constant status-approved u3)
(define-constant status-rejected u4)
(define-constant status-completed u5)

;; Token constants
(define-constant token-decimals u6)
(define-constant initial-supply u1000000000000)

;; Data Variables
(define-data-var total-token-supply uint initial-supply)
(define-data-var grant-pool-balance uint initial-supply)
(define-data-var proposal-counter uint u0)
(define-data-var milestone-counter uint u0)
(define-data-var voting-threshold uint u100)
(define-data-var minimum-votes uint u5)
(define-data-var contract-initialized bool false)

;; Data Maps

;; Token balances
(define-map token-balances
  principal
  uint
)

;; Proposals
(define-map proposals
  uint
  {
    proposer: principal,
    title: (string-ascii 100),
    description: (string-ascii 500),
    category: (string-ascii 50),
    requested-amount: uint,
    awarded-amount: uint,
    votes-for: uint,
    votes-against: uint,
    status: uint,
    created-at: uint,
    updated-at: uint
  }
)

;; Voting records
(define-map votes
  { proposal-id: uint, voter: principal }
  { vote: bool, voted-at: uint }
)

;; Milestones
(define-map milestones
  uint
  {
    proposal-id: uint,
    title: (string-ascii 100),
    description: (string-ascii 300),
    token-amount: uint,
    completed: bool,
    verified: bool,
    created-at: uint,
    completed-at: uint
  }
)

;; Proposal milestone mapping
(define-map proposal-milestones
  uint
  (list 20 uint)
)

;; Authorized reviewers
(define-map authorized-reviewers
  principal
  bool
)

;; Token allocations tracking
(define-map token-allocations
  uint
  {
    total-allocated: uint,
    total-released: uint,
    pending-release: uint
  }
)

;; Read-only functions

(define-read-only (get-balance (account principal))
  (ok (default-to u0 (map-get? token-balances account)))
)

(define-read-only (get-total-supply)
  (ok (var-get total-token-supply))
)

(define-read-only (get-grant-pool-balance)
  (ok (var-get grant-pool-balance))
)

(define-read-only (get-proposal (proposal-id uint))
  (ok (map-get? proposals proposal-id))
)

(define-read-only (get-proposal-count)
  (ok (var-get proposal-counter))
)

(define-read-only (get-vote (proposal-id uint) (voter principal))
  (ok (map-get? votes { proposal-id: proposal-id, voter: voter }))
)

(define-read-only (get-milestone (milestone-id uint))
  (ok (map-get? milestones milestone-id))
)

(define-read-only (get-proposal-milestones (proposal-id uint))
  (ok (default-to (list) (map-get? proposal-milestones proposal-id)))
)

(define-read-only (is-authorized-reviewer (reviewer principal))
  (ok (default-to false (map-get? authorized-reviewers reviewer)))
)

(define-read-only (get-voting-threshold)
  (ok (var-get voting-threshold))
)

(define-read-only (get-minimum-votes)
  (ok (var-get minimum-votes))
)

(define-read-only (get-token-allocation (proposal-id uint))
  (ok (map-get? token-allocations proposal-id))
)

(define-read-only (calculate-vote-result (proposal-id uint))
  (let
    (
      (proposal (unwrap! (map-get? proposals proposal-id) err-not-found))
      (votes-for (get votes-for proposal))
      (votes-against (get votes-against proposal))
      (total-votes (+ votes-for votes-against))
    )
    (ok {
      votes-for: votes-for,
      votes-against: votes-against,
      total-votes: total-votes,
      approved: (and 
        (>= total-votes (var-get minimum-votes))
        (>= (* votes-for u100) (* total-votes (var-get voting-threshold)))
      )
    })
  )
)

;; Private functions

(define-private (mint-tokens (recipient principal) (amount uint))
  (begin
    (map-set token-balances recipient 
      (+ (default-to u0 (map-get? token-balances recipient)) amount)
    )
    true
  )
)

(define-private (burn-tokens (account principal) (amount uint))
  (let
    (
      (current-balance (default-to u0 (map-get? token-balances account)))
    )
    (if (>= current-balance amount)
      (begin
        (map-set token-balances account (- current-balance amount))
        (ok true)
      )
      err-insufficient-funds
    )
  )
)

(define-private (transfer-from-pool (recipient principal) (amount uint))
  (let
    (
      (pool-balance (var-get grant-pool-balance))
    )
    (if (>= pool-balance amount)
      (begin
        (var-set grant-pool-balance (- pool-balance amount))
        (mint-tokens recipient amount)
        (ok true)
      )
      err-insufficient-funds
    )
  )
)

;; Public functions

(define-public (initialize-contract)
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (not (var-get contract-initialized)) err-already-exists)
    (var-set contract-initialized true)
    (map-set authorized-reviewers contract-owner true)
    (ok true)
  )
)

(define-public (add-authorized-reviewer (reviewer principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (map-set authorized-reviewers reviewer true)
    (ok true)
  )
)

(define-public (remove-authorized-reviewer (reviewer principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (map-set authorized-reviewers reviewer false)
    (ok true)
  )
)

(define-public (set-voting-threshold (threshold uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (<= threshold u100) err-invalid-amount)
    (var-set voting-threshold threshold)
    (ok true)
  )
)

(define-public (set-minimum-votes (min-votes uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (var-set minimum-votes min-votes)
    (ok true)
  )
)

(define-public (submit-proposal 
  (title (string-ascii 100))
  (description (string-ascii 500))
  (category (string-ascii 50))
  (requested-amount uint)
)
  (let
    (
      (new-proposal-id (+ (var-get proposal-counter) u1))
      (current-height stacks-block-height)
    )
    (asserts! (> requested-amount u0) err-invalid-amount)
    (map-set proposals new-proposal-id {
      proposer: tx-sender,
      title: title,
      description: description,
      category: category,
      requested-amount: requested-amount,
      awarded-amount: u0,
      votes-for: u0,
      votes-against: u0,
      status: status-pending,
      created-at: current-height,
      updated-at: current-height
    })
    (var-set proposal-counter new-proposal-id)
    (ok new-proposal-id)
  )
)

(define-public (vote-on-proposal (proposal-id uint) (vote-for bool))
  (let
    (
      (proposal (unwrap! (map-get? proposals proposal-id) err-not-found))
      (existing-vote (map-get? votes { proposal-id: proposal-id, voter: tx-sender }))
      (current-height stacks-block-height)
    )
    (asserts! (is-none existing-vote) err-already-voted)
    (asserts! (is-eq (get status proposal) status-active) err-invalid-status)
    (map-set votes 
      { proposal-id: proposal-id, voter: tx-sender }
      { vote: vote-for, voted-at: current-height }
    )
    (if vote-for
      (map-set proposals proposal-id 
        (merge proposal { 
          votes-for: (+ (get votes-for proposal) u1),
          updated-at: current-height
        })
      )
      (map-set proposals proposal-id 
        (merge proposal { 
          votes-against: (+ (get votes-against proposal) u1),
          updated-at: current-height
        })
      )
    )
    (ok true)
  )
)

(define-public (activate-proposal (proposal-id uint))
  (let
    (
      (proposal (unwrap! (map-get? proposals proposal-id) err-not-found))
      (current-height stacks-block-height)
    )
    (asserts! (default-to false (map-get? authorized-reviewers tx-sender)) err-unauthorized)
    (asserts! (is-eq (get status proposal) status-pending) err-invalid-status)
    (map-set proposals proposal-id 
      (merge proposal { 
        status: status-active,
        updated-at: current-height
      })
    )
    (ok true)
  )
)

(define-public (approve-proposal (proposal-id uint))
  (let
    (
      (proposal (unwrap! (map-get? proposals proposal-id) err-not-found))
      (vote-result (unwrap! (calculate-vote-result proposal-id) err-not-found))
      (current-height stacks-block-height)
      (requested-amount (get requested-amount proposal))
    )
    (asserts! (default-to false (map-get? authorized-reviewers tx-sender)) err-unauthorized)
    (asserts! (is-eq (get status proposal) status-active) err-invalid-status)
    (asserts! (get approved vote-result) err-unauthorized)
    (try! (transfer-from-pool (get proposer proposal) requested-amount))
    (map-set proposals proposal-id 
      (merge proposal { 
        status: status-approved,
        awarded-amount: requested-amount,
        updated-at: current-height
      })
    )
    (map-set token-allocations proposal-id {
      total-allocated: requested-amount,
      total-released: requested-amount,
      pending-release: u0
    })
    (ok true)
  )
)

(define-public (reject-proposal (proposal-id uint))
  (let
    (
      (proposal (unwrap! (map-get? proposals proposal-id) err-not-found))
      (current-height stacks-block-height)
    )
    (asserts! (default-to false (map-get? authorized-reviewers tx-sender)) err-unauthorized)
    (asserts! (is-eq (get status proposal) status-active) err-invalid-status)
    (map-set proposals proposal-id 
      (merge proposal { 
        status: status-rejected,
        updated-at: current-height
      })
    )
    (ok true)
  )
)

(define-public (create-milestone
  (proposal-id uint)
  (title (string-ascii 100))
  (description (string-ascii 300))
  (token-amount uint)
)
  (let
    (
      (proposal (unwrap! (map-get? proposals proposal-id) err-not-found))
      (new-milestone-id (+ (var-get milestone-counter) u1))
      (current-milestones (default-to (list) (map-get? proposal-milestones proposal-id)))
      (current-height stacks-block-height)
    )
    (asserts! (is-eq tx-sender (get proposer proposal)) err-unauthorized)
    (asserts! (is-eq (get status proposal) status-approved) err-proposal-not-approved)
    (asserts! (> token-amount u0) err-invalid-amount)
    (map-set milestones new-milestone-id {
      proposal-id: proposal-id,
      title: title,
      description: description,
      token-amount: token-amount,
      completed: false,
      verified: false,
      created-at: current-height,
      completed-at: u0
    })
    (map-set proposal-milestones proposal-id 
      (unwrap-panic (as-max-len? (append current-milestones new-milestone-id) u20))
    )
    (var-set milestone-counter new-milestone-id)
    (ok new-milestone-id)
  )
)

(define-public (complete-milestone (milestone-id uint))
  (let
    (
      (milestone (unwrap! (map-get? milestones milestone-id) err-milestone-not-found))
      (proposal (unwrap! (map-get? proposals (get proposal-id milestone)) err-not-found))
      (current-height stacks-block-height)
    )
    (asserts! (is-eq tx-sender (get proposer proposal)) err-unauthorized)
    (asserts! (not (get completed milestone)) err-milestone-completed)
    (map-set milestones milestone-id 
      (merge milestone { 
        completed: true,
        completed-at: current-height
      })
    )
    (ok true)
  )
)

(define-public (verify-milestone (milestone-id uint))
  (let
    (
      (milestone (unwrap! (map-get? milestones milestone-id) err-milestone-not-found))
      (proposal (unwrap! (map-get? proposals (get proposal-id milestone)) err-not-found))
      (token-amount (get token-amount milestone))
      (proposal-id (get proposal-id milestone))
      (allocation (default-to 
        { total-allocated: u0, total-released: u0, pending-release: u0 }
        (map-get? token-allocations proposal-id)
      ))
    )
    (asserts! (default-to false (map-get? authorized-reviewers tx-sender)) err-unauthorized)
    (asserts! (get completed milestone) err-invalid-status)
    (asserts! (not (get verified milestone)) err-milestone-completed)
    (try! (transfer-from-pool (get proposer proposal) token-amount))
    (map-set milestones milestone-id 
      (merge milestone { verified: true })
    )
    (map-set token-allocations proposal-id {
      total-allocated: (+ (get total-allocated allocation) token-amount),
      total-released: (+ (get total-released allocation) token-amount),
      pending-release: (get pending-release allocation)
    })
    (ok true)
  )
)

(define-public (transfer-tokens (recipient principal) (amount uint))
  (let
    (
      (sender-balance (default-to u0 (map-get? token-balances tx-sender)))
    )
    (asserts! (> amount u0) err-invalid-amount)
    (asserts! (>= sender-balance amount) err-insufficient-funds)
    (try! (burn-tokens tx-sender amount))
    (mint-tokens recipient amount)
    (ok true)
  )
)

(define-public (complete-proposal (proposal-id uint))
  (let
    (
      (proposal (unwrap! (map-get? proposals proposal-id) err-not-found))
      (current-height stacks-block-height)
    )
    (asserts! (is-eq tx-sender (get proposer proposal)) err-unauthorized)
    (asserts! (is-eq (get status proposal) status-approved) err-invalid-status)
    (map-set proposals proposal-id 
      (merge proposal { 
        status: status-completed,
        updated-at: current-height
      })
    )
    (ok true)
  )
)


