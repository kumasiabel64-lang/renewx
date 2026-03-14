;; RenewX - Blockchain Renewable Energy Investment Index
;; A decentralized platform for tracking, rating, and certifying green energy investments

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-unauthorized (err u102))
(define-constant err-invalid-input (err u103))
(define-constant err-already-exists (err u104))
(define-constant err-insufficient-funds (err u105))
(define-constant err-project-inactive (err u106))
(define-constant err-invalid-rating (err u107))
(define-constant err-contract-paused (err u108))

;; Data Variables
(define-data-var project-counter uint u0)
(define-data-var certification-counter uint u0)
(define-data-var contract-paused bool false)
(define-data-var total-investments uint u0)
(define-data-var total-carbon-offset uint u0)

;; Project Status Constants
(define-constant status-pending u0)
(define-constant status-active u1)
(define-constant status-suspended u2)
(define-constant status-completed u3)

;; Energy Type Constants
(define-constant type-solar u1)
(define-constant type-wind u2)
(define-constant type-hydro u3)
(define-constant type-geothermal u4)
(define-constant type-biomass u5)

;; Data Maps

;; Project Registry
(define-map projects
  { project-id: uint }
  {
    name: (string-ascii 100),
    energy-type: uint,
    capacity: uint,
    location: (string-ascii 100),
    owner: principal,
    status: uint,
    created-at: uint,
    total-investment: uint,
    carbon-offset: uint,
    energy-generated: uint
  }
)

;; Project Ratings
(define-map project-ratings
  { project-id: uint }
  {
    efficiency-score: uint,
    carbon-score: uint,
    impact-score: uint,
    composite-score: uint,
    last-updated: uint,
    update-count: uint
  }
)

;; Investment Ledger
(define-map investments
  { investor: principal, project-id: uint }
  {
    amount: uint,
    invested-at: uint,
    returns: uint,
    withdrawn: bool
  }
)

;; Investor Portfolio Tracking
(define-map investor-stats
  { investor: principal }
  {
    total-invested: uint,
    active-projects: uint,
    total-returns: uint,
    portfolio-score: uint
  }
)

;; Certifications
(define-map certifications
  { cert-id: uint }
  {
    project-id: uint,
    cert-type: (string-ascii 50),
    issued-by: principal,
    issued-at: uint,
    expires-at: uint,
    active: bool
  }
)

;; Project Performance History
(define-map performance-records
  { project-id: uint, timestamp: uint }
  {
    energy-output: uint,
    carbon-reduced: uint,
    efficiency: uint,
    recorded-by: principal
  }
)

;; Administrator Access Control
(define-map administrators
  { admin: principal }
  { authorized: bool }
)

;; Read-Only Functions

;; Get project details
(define-read-only (get-project (project-id uint))
  (map-get? projects { project-id: project-id })
)

;; Get project rating
(define-read-only (get-project-rating (project-id uint))
  (map-get? project-ratings { project-id: project-id })
)

;; Get investment details
(define-read-only (get-investment (investor principal) (project-id uint))
  (map-get? investments { investor: investor, project-id: project-id })
)

;; Get investor statistics
(define-read-only (get-investor-stats (investor principal))
  (map-get? investor-stats { investor: investor })
)

;; Get certification
(define-read-only (get-certification (cert-id uint))
  (map-get? certifications { cert-id: cert-id })
)

;; Get performance record
(define-read-only (get-performance (project-id uint) (timestamp uint))
  (map-get? performance-records { project-id: project-id, timestamp: timestamp })
)

;; Check if user is administrator
(define-read-only (is-administrator (admin principal))
  (default-to false (get authorized (map-get? administrators { admin: admin })))
)

;; Get total projects count
(define-read-only (get-project-count)
  (ok (var-get project-counter))
)

;; Get total investments
(define-read-only (get-total-investments)
  (ok (var-get total-investments))
)

;; Get total carbon offset
(define-read-only (get-total-carbon-offset)
  (ok (var-get total-carbon-offset))
)

;; Check if contract is paused
(define-read-only (is-contract-paused)
  (ok (var-get contract-paused))
)

;; Calculate composite rating score
(define-read-only (calculate-composite-score (efficiency uint) (carbon uint) (impact uint))
  (let
    (
      (weighted-efficiency (* efficiency u40))
      (weighted-carbon (* carbon u35))
      (weighted-impact (* impact u25))
      (total (+ (+ weighted-efficiency weighted-carbon) weighted-impact))
    )
    (ok (/ total u100))
  )
)

;; Public Functions

;; Register a new renewable energy project
(define-public (register-project 
  (name (string-ascii 100))
  (energy-type uint)
  (capacity uint)
  (location (string-ascii 100)))
  (let
    (
      (new-project-id (+ (var-get project-counter) u1))
    )
    (asserts! (not (var-get contract-paused)) err-contract-paused)
    (asserts! (> capacity u0) err-invalid-input)
    (asserts! (<= energy-type u5) err-invalid-input)
    (asserts! (>= energy-type u1) err-invalid-input)
    
    (map-set projects
      { project-id: new-project-id }
      {
        name: name,
        energy-type: energy-type,
        capacity: capacity,
        location: location,
        owner: tx-sender,
        status: status-pending,
        created-at: burn-block-height,
        total-investment: u0,
        carbon-offset: u0,
        energy-generated: u0
      }
    )
    
    (map-set project-ratings
      { project-id: new-project-id }
      {
        efficiency-score: u50,
        carbon-score: u50,
        impact-score: u50,
        composite-score: u50,
        last-updated: burn-block-height,
        update-count: u0
      }
    )
    
    (var-set project-counter new-project-id)
    (ok new-project-id)
  )
)

;; Invest in a renewable project
(define-public (invest-in-project (project-id uint) (amount uint))
  (let
    (
      (project (unwrap! (get-project project-id) err-not-found))
      (existing-investment (get-investment tx-sender project-id))
      (investor-info (default-to 
        { total-invested: u0, active-projects: u0, total-returns: u0, portfolio-score: u0 }
        (get-investor-stats tx-sender)))
    )
    (asserts! (not (var-get contract-paused)) err-contract-paused)
    (asserts! (is-eq (get status project) status-active) err-project-inactive)
    (asserts! (> amount u0) err-invalid-input)
    
    (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
    
    (match existing-investment
      existing
        (map-set investments
          { investor: tx-sender, project-id: project-id }
          (merge existing { amount: (+ (get amount existing) amount) })
        )
      (map-set investments
        { investor: tx-sender, project-id: project-id }
        {
          amount: amount,
          invested-at: burn-block-height,
          returns: u0,
          withdrawn: false
        }
      )
    )
    
    (map-set projects
      { project-id: project-id }
      (merge project { total-investment: (+ (get total-investment project) amount) })
    )
    
    (map-set investor-stats
      { investor: tx-sender }
      (merge investor-info {
        total-invested: (+ (get total-invested investor-info) amount),
        active-projects: (if (is-none existing-investment) 
          (+ (get active-projects investor-info) u1)
          (get active-projects investor-info))
      })
    )
    
    (var-set total-investments (+ (var-get total-investments) amount))
    (ok true)
  )
)

;; Update project rating (admin only)
(define-public (update-project-rating 
  (project-id uint)
  (efficiency uint)
  (carbon uint)
  (impact uint))
  (let
    (
      (project (unwrap! (get-project project-id) err-not-found))
      (current-rating (unwrap! (get-project-rating project-id) err-not-found))
      (composite (unwrap! (calculate-composite-score efficiency carbon impact) err-invalid-rating))
    )
    (asserts! (or (is-eq tx-sender contract-owner) (is-administrator tx-sender)) err-unauthorized)
    (asserts! (and (<= efficiency u100) (<= carbon u100) (<= impact u100)) err-invalid-rating)
    
    (map-set project-ratings
      { project-id: project-id }
      {
        efficiency-score: efficiency,
        carbon-score: carbon,
        impact-score: impact,
        composite-score: composite,
        last-updated: burn-block-height,
        update-count: (+ (get update-count current-rating) u1)
      }
    )
    
    (ok composite)
  )
)

;; Activate project (admin only)
(define-public (activate-project (project-id uint))
  (let
    (
      (project (unwrap! (get-project project-id) err-not-found))
    )
    (asserts! (or (is-eq tx-sender contract-owner) (is-administrator tx-sender)) err-unauthorized)
    
    (map-set projects
      { project-id: project-id }
      (merge project { status: status-active })
    )
    
    (ok true)
  )
)

;; Issue certification
(define-public (issue-certification
  (project-id uint)
  (cert-type (string-ascii 50))
  (validity-days uint))
  (let
    (
      (new-cert-id (+ (var-get certification-counter) u1))
      (project (unwrap! (get-project project-id) err-not-found))
    )
    (asserts! (or (is-eq tx-sender contract-owner) (is-administrator tx-sender)) err-unauthorized)
    (asserts! (> validity-days u0) err-invalid-input)
    
    (map-set certifications
      { cert-id: new-cert-id }
      {
        project-id: project-id,
        cert-type: cert-type,
        issued-by: tx-sender,
        issued-at: burn-block-height,
        expires-at: (+ burn-block-height validity-days),
        active: true
      }
    )
    
    (var-set certification-counter new-cert-id)
    (ok new-cert-id)
  )
)

;; Record project performance
(define-public (record-performance
  (project-id uint)
  (energy-output uint)
  (carbon-reduced uint)
  (efficiency uint))
  (let
    (
      (project (unwrap! (get-project project-id) err-not-found))
    )
    (asserts! (is-eq tx-sender (get owner project)) err-unauthorized)
    (asserts! (is-eq (get status project) status-active) err-project-inactive)
    
    (map-set performance-records
      { project-id: project-id, timestamp: burn-block-height }
      {
        energy-output: energy-output,
        carbon-reduced: carbon-reduced,
        efficiency: efficiency,
        recorded-by: tx-sender
      }
    )
    
    (map-set projects
      { project-id: project-id }
      (merge project {
        energy-generated: (+ (get energy-generated project) energy-output),
        carbon-offset: (+ (get carbon-offset project) carbon-reduced)
      })
    )
    
    (var-set total-carbon-offset (+ (var-get total-carbon-offset) carbon-reduced))
    (ok true)
  )
)

;; Add administrator
(define-public (add-administrator (admin principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (map-set administrators
      { admin: admin }
      { authorized: true }
    )
    (ok true)
  )
)

;; Remove administrator
(define-public (remove-administrator (admin principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (map-set administrators
      { admin: admin }
      { authorized: false }
    )
    (ok true)
  )
)

;; Pause contract (emergency)
(define-public (pause-contract)
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (var-set contract-paused true)
    (ok true)
  )
)

;; Resume contract
(define-public (resume-contract)
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (var-set contract-paused false)
    (ok true)
  )
)

;; Suspend project
(define-public (suspend-project (project-id uint))
  (let
    (
      (project (unwrap! (get-project project-id) err-not-found))
    )
    (asserts! (or (is-eq tx-sender contract-owner) (is-administrator tx-sender)) err-unauthorized)
    
    (map-set projects
      { project-id: project-id }
      (merge project { status: status-suspended })
    )
    
    (ok true)
  )
)

;; Complete project
(define-public (complete-project (project-id uint))
  (let
    (
      (project (unwrap! (get-project project-id) err-not-found))
    )
    (asserts! (or (is-eq tx-sender (get owner project)) (is-eq tx-sender contract-owner)) err-unauthorized)
    
    (map-set projects
      { project-id: project-id }
      (merge project { status: status-completed })
    )
    
    (ok true)
  )
)

