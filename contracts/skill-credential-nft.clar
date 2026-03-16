;; Apprenticeship Skill Proof - Blockchain-Backed Training Credential System
;; This contract manages skill-based NFTs representing verified training completions

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-authorized (err u101))
(define-constant err-token-not-found (err u102))
(define-constant err-already-exists (err u103))
(define-constant err-invalid-recipient (err u104))
(define-constant err-org-not-active (err u105))
(define-constant err-invalid-skill (err u106))
(define-constant err-not-token-owner (err u107))
(define-constant err-org-not-found (err u108))
(define-constant err-category-not-found (err u109))
(define-constant err-invalid-level (err u110))

;; Data Variables
(define-data-var token-id-nonce uint u0)
(define-data-var org-id-nonce uint u0)
(define-data-var category-id-nonce uint u0)
(define-data-var contract-paused bool false)

;; Data Maps

;; Skill Credential NFT data structure
(define-map skill-credentials
  uint
  {
    owner: principal,
    skill-name: (string-ascii 100),
    skill-description: (string-utf8 500),
    category-id: uint,
    proficiency-level: uint,
    issuing-org-id: uint,
    issue-date: uint,
    expiry-date: (optional uint),
    training-hours: uint,
    metadata-uri: (string-utf8 256)
  }
)

;; Organization registry
(define-map training-organizations
  uint
  {
    org-principal: principal,
    org-name: (string-utf8 200),
    org-description: (string-utf8 500),
    registration-date: uint,
    is-active: bool,
    verification-status: bool,
    credentials-issued: uint,
    contact-info: (string-utf8 200)
  }
)

;; Principal to organization ID mapping
(define-map principal-to-org-id principal uint)

;; Skill categories
(define-map skill-categories
  uint
  {
    category-name: (string-ascii 100),
    category-description: (string-utf8 300),
    parent-category: (optional uint),
    is-active: bool
  }
)

;; Token ownership tracking
(define-map token-owners uint principal)

;; User credential count
(define-map user-credential-count principal uint)

;; Organization credential tracking
(define-map org-credential-list { org-id: uint, index: uint } uint)
(define-map org-credential-count uint uint)

;; User credential portfolio
(define-map user-credential-list { user: principal, index: uint } uint)

;; Skill name to token IDs (for searching)
(define-map skill-name-registry (string-ascii 100) (list 100 uint))

;; Read-only functions

(define-read-only (get-credential-details (token-id uint))
  (map-get? skill-credentials token-id)
)

(define-read-only (get-credential-owner (token-id uint))
  (ok (map-get? token-owners token-id))
)

(define-read-only (get-organization-info (org-id uint))
  (map-get? training-organizations org-id)
)

(define-read-only (get-org-by-principal (org-principal principal))
  (match (map-get? principal-to-org-id org-principal)
    org-id (map-get? training-organizations org-id)
    none
  )
)

(define-read-only (get-skill-category (category-id uint))
  (map-get? skill-categories category-id)
)

(define-read-only (get-user-credential-count (user principal))
  (default-to u0 (map-get? user-credential-count user))
)

(define-read-only (get-org-credential-count (org-id uint))
  (default-to u0 (map-get? org-credential-count org-id))
)

(define-read-only (get-total-credentials)
  (var-get token-id-nonce)
)

(define-read-only (get-total-organizations)
  (var-get org-id-nonce)
)

(define-read-only (get-total-categories)
  (var-get category-id-nonce)
)

(define-read-only (is-contract-paused)
  (var-get contract-paused)
)

(define-read-only (verify-credential-authenticity (token-id uint))
  (match (map-get? skill-credentials token-id)
    credential
    (let
      (
        (org-id (get issuing-org-id credential))
        (org-info (map-get? training-organizations org-id))
      )
      (match org-info
        org
        (ok {
          is-valid: (get is-active org),
          is-verified: (get verification-status org),
          issuer: (get org-name org)
        })
        (err err-org-not-found)
      )
    )
    (err err-token-not-found)
  )
)

(define-read-only (get-user-credential-at-index (user principal) (index uint))
  (map-get? user-credential-list { user: user, index: index })
)

(define-read-only (get-org-credential-at-index (org-id uint) (index uint))
  (map-get? org-credential-list { org-id: org-id, index: index })
)

;; Private functions

(define-private (is-contract-owner)
  (is-eq tx-sender contract-owner)
)

(define-private (is-authorized-org (org-id uint))
  (match (map-get? principal-to-org-id tx-sender)
    sender-org-id
    (and
      (is-eq sender-org-id org-id)
      (match (map-get? training-organizations org-id)
        org (and (get is-active org) (get verification-status org))
        false
      )
    )
    false
  )
)

;; Public functions

;; Administrative Functions

(define-public (register-training-organization
  (org-principal principal)
  (org-name (string-utf8 200))
  (org-description (string-utf8 500))
  (contact-info (string-utf8 200))
)
  (let
    (
      (new-org-id (+ (var-get org-id-nonce) u1))
    )
    (asserts! (is-contract-owner) err-owner-only)
    (asserts! (is-none (map-get? principal-to-org-id org-principal)) err-already-exists)
    
    (map-set training-organizations
      new-org-id
      {
        org-principal: org-principal,
        org-name: org-name,
        org-description: org-description,
        registration-date: stacks-block-height,
        is-active: true,
        verification-status: true,
        credentials-issued: u0,
        contact-info: contact-info
      }
    )
    
    (map-set principal-to-org-id org-principal new-org-id)
    (var-set org-id-nonce new-org-id)
    (ok new-org-id)
  )
)

(define-public (update-organization-status (org-id uint) (is-active bool) (verification-status bool))
  (let
    (
      (org-data (unwrap! (map-get? training-organizations org-id) err-org-not-found))
    )
    (asserts! (is-contract-owner) err-owner-only)
    
    (map-set training-organizations
      org-id
      (merge org-data { is-active: is-active, verification-status: verification-status })
    )
    (ok true)
  )
)

(define-public (create-skill-category
  (category-name (string-ascii 100))
  (category-description (string-utf8 300))
  (parent-category (optional uint))
)
  (let
    (
      (new-category-id (+ (var-get category-id-nonce) u1))
    )
    (asserts! (is-contract-owner) err-owner-only)
    
    (map-set skill-categories
      new-category-id
      {
        category-name: category-name,
        category-description: category-description,
        parent-category: parent-category,
        is-active: true
      }
    )
    
    (var-set category-id-nonce new-category-id)
    (ok new-category-id)
  )
)

(define-public (toggle-contract-pause)
  (begin
    (asserts! (is-contract-owner) err-owner-only)
    (var-set contract-paused (not (var-get contract-paused)))
    (ok (var-get contract-paused))
  )
)

;; Credential Management Functions

(define-public (mint-skill-credential
  (recipient principal)
  (skill-name (string-ascii 100))
  (skill-description (string-utf8 500))
  (category-id uint)
  (proficiency-level uint)
  (expiry-date (optional uint))
  (training-hours uint)
  (metadata-uri (string-utf8 256))
)
  (let
    (
      (new-token-id (+ (var-get token-id-nonce) u1))
      (org-id (unwrap! (map-get? principal-to-org-id tx-sender) err-not-authorized))
      (org-data (unwrap! (map-get? training-organizations org-id) err-org-not-found))
      (category (unwrap! (map-get? skill-categories category-id) err-category-not-found))
      (user-count (default-to u0 (map-get? user-credential-count recipient)))
      (org-count (default-to u0 (map-get? org-credential-count org-id)))
    )
    (asserts! (not (var-get contract-paused)) err-not-authorized)
    (asserts! (get is-active org-data) err-org-not-active)
    (asserts! (get verification-status org-data) err-not-authorized)
    (asserts! (get is-active category) err-invalid-skill)
    (asserts! (<= proficiency-level u5) err-invalid-level)
    (asserts! (not (is-eq recipient contract-owner)) err-invalid-recipient)
    
    (map-set skill-credentials
      new-token-id
      {
        owner: recipient,
        skill-name: skill-name,
        skill-description: skill-description,
        category-id: category-id,
        proficiency-level: proficiency-level,
        issuing-org-id: org-id,
        issue-date: stacks-block-height,
        expiry-date: expiry-date,
        training-hours: training-hours,
        metadata-uri: metadata-uri
      }
    )
    
    (map-set token-owners new-token-id recipient)
    (map-set user-credential-count recipient (+ user-count u1))
    (map-set user-credential-list { user: recipient, index: user-count } new-token-id)
    
    (map-set org-credential-count org-id (+ org-count u1))
    (map-set org-credential-list { org-id: org-id, index: org-count } new-token-id)
    
    (map-set training-organizations
      org-id
      (merge org-data { credentials-issued: (+ (get credentials-issued org-data) u1) })
    )
    
    (var-set token-id-nonce new-token-id)
    (ok new-token-id)
  )
)

(define-public (transfer-credential (token-id uint) (sender principal) (recipient principal))
  (let
    (
      (credential (unwrap! (map-get? skill-credentials token-id) err-token-not-found))
      (current-owner (unwrap! (map-get? token-owners token-id) err-token-not-found))
      (recipient-count (default-to u0 (map-get? user-credential-count recipient)))
    )
    (asserts! (is-eq tx-sender current-owner) err-not-token-owner)
    (asserts! (is-eq sender current-owner) err-not-token-owner)
    (asserts! (not (is-eq sender recipient)) err-invalid-recipient)
    (asserts! (not (var-get contract-paused)) err-not-authorized)
    
    (map-set skill-credentials
      token-id
      (merge credential { owner: recipient })
    )
    
    (map-set token-owners token-id recipient)
    (map-set user-credential-count recipient (+ recipient-count u1))
    (map-set user-credential-list { user: recipient, index: recipient-count } token-id)
    
    (ok true)
  )
)

(define-public (burn-credential (token-id uint))
  (let
    (
      (credential (unwrap! (map-get? skill-credentials token-id) err-token-not-found))
      (current-owner (unwrap! (map-get? token-owners token-id) err-token-not-found))
    )
    (asserts! (is-eq tx-sender current-owner) err-not-token-owner)
    (asserts! (not (var-get contract-paused)) err-not-authorized)
    
    (map-delete skill-credentials token-id)
    (map-delete token-owners token-id)
    
    (ok true)
  )
)

(define-public (update-credential-metadata (token-id uint) (new-metadata-uri (string-utf8 256)))
  (let
    (
      (credential (unwrap! (map-get? skill-credentials token-id) err-token-not-found))
      (org-id (get issuing-org-id credential))
    )
    (asserts! (is-authorized-org org-id) err-not-authorized)
    
    (map-set skill-credentials
      token-id
      (merge credential { metadata-uri: new-metadata-uri })
    )
    
    (ok true)
  )
)

(define-public (extend-credential-expiry (token-id uint) (new-expiry-date uint))
  (let
    (
      (credential (unwrap! (map-get? skill-credentials token-id) err-token-not-found))
      (org-id (get issuing-org-id credential))
    )
    (asserts! (is-authorized-org org-id) err-not-authorized)
    (asserts! (> new-expiry-date stacks-block-height) err-invalid-skill)
    
    (map-set skill-credentials
      token-id
      (merge credential { expiry-date: (some new-expiry-date) })
    )
    
    (ok true)
  )
)

;; title: skill-credential-nft
;; version:
;; summary:
;; description:

;; traits
;;

;; token definitions
;;

;; constants
;;

;; data vars
;;

;; data maps
;;

;; public functions
;;

;; read only functions
;;

;; private functions
;;

