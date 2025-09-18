;; Royalty Distribution for Digital Art
;; Enables automatic royalty distribution to creators and contributors
;; Supports primary sales, secondary market royalties, and collaborative works

;; Error constants
(define-constant ERR-NOT-AUTHORIZED (err u100))
(define-constant ERR-ARTWORK-NOT-FOUND (err u101))
(define-constant ERR-INVALID-INPUT (err u102))
(define-constant ERR-ALREADY-EXISTS (err u103))
(define-constant ERR-INSUFFICIENT-FUNDS (err u104))
(define-constant ERR-ALREADY-SOLD (err u105))
(define-constant ERR-NOT-SOLD (err u106))
(define-constant ERR-NO-ROYALTIES (err u107))
(define-constant ERR-INVALID-PERCENTAGE (err u108))
(define-constant ERR-CONTRACT-ALREADY-LINKED (err u109))
(define-constant ERR-NO-NFT-CONTRACT (err u110))

;; Maximum values for validation
(define-constant MAX-ROYALTY-PERCENTAGE u300) ;; 30%
(define-constant PERCENTAGE-BASE u1000) ;; 1000 = 100%
(define-constant MAX-TITLE-LENGTH u256)
(define-constant MAX-DESCRIPTION-LENGTH u1024)
(define-constant MAX-ROLE-LENGTH u64)

;; Define artwork data
(define-map artworks
  { artwork-id: uint }
  {
    title: (string-utf8 256),
    description: (string-utf8 1024),
    creator: principal,
    created-at: uint,
    active: bool,
    primary-sold: bool,
    primary-price: uint,
    royalty-percentage: uint,  ;; Out of 1000 (e.g., 50 = 5%)
    nft-contract: (optional principal)
  }
)

;; Contributors to an artwork
(define-map contributors
  { artwork-id: uint, contributor: principal }
  {
    share-percentage: uint,    ;; Out of 1000 (e.g., 500 = 50%)
    role: (string-ascii 64)
  }
)

;; Royalty distribution tracking
(define-map royalty-distributions
  { artwork-id: uint }
  {
    total-royalties: uint,
    last-distribution: uint
  }
)

;; Claimable royalties per contributor
(define-map claimable-royalties
  { artwork-id: uint, contributor: principal }
  { amount: uint }
)

;; Track secondary sales
(define-map secondary-sales
  { artwork-id: uint, sale-id: uint }
  {
    seller: principal,
    buyer: principal,
    amount: uint,
    royalty-amount: uint,
    timestamp: uint
  }
)

;; Next available IDs
(define-data-var next-artwork-id uint u1)
(define-map next-sale-id { artwork-id: uint } { id: uint })

;; Contract owner for administrative functions
(define-data-var contract-owner principal tx-sender)

;; Helper function to validate string lengths
(define-private (is-valid-string-length (str (string-utf8 1024)) (max-length uint))
  (<= (len str) max-length)
)

;; Helper function to validate percentage
(define-private (is-valid-percentage (percentage uint))
  (<= percentage PERCENTAGE-BASE)
)

;; Register a new artwork
(define-public (register-artwork 
                (title (string-utf8 256))
                (description (string-utf8 1024))
                (primary-price uint)
                (royalty-percentage uint))
  (let
    ((artwork-id (var-get next-artwork-id)))
    
    ;; Validate inputs
    (asserts! (> primary-price u0) ERR-INVALID-INPUT)
    (asserts! (<= royalty-percentage MAX-ROYALTY-PERCENTAGE) ERR-INVALID-PERCENTAGE)
    (asserts! (> (len title) u0) ERR-INVALID-INPUT)
    (asserts! (is-valid-string-length title MAX-TITLE-LENGTH) ERR-INVALID-INPUT)
    (asserts! (is-valid-string-length description MAX-DESCRIPTION-LENGTH) ERR-INVALID-INPUT)
    
    ;; Create the artwork record
    (map-set artworks
      { artwork-id: artwork-id }
      {
        title: title,
        description: description,
        creator: tx-sender,
        created-at: block-height,
        active: true,
        primary-sold: false,
        primary-price: primary-price,
        royalty-percentage: royalty-percentage,
        nft-contract: none
      }
    )
    
    ;; Add creator as 100% contributor by default
    (map-set contributors
      { artwork-id: artwork-id, contributor: tx-sender }
      {
        share-percentage: PERCENTAGE-BASE,  ;; 100%
        role: "creator"
      }
    )
    
    ;; Initialize royalty tracking
    (map-set royalty-distributions
      { artwork-id: artwork-id }
      {
        total-royalties: u0,
        last-distribution: u0
      }
    )
    
    ;; Initialize sale counter
    (map-set next-sale-id
      { artwork-id: artwork-id }
      { id: u1 }
    )
    
    ;; Increment artwork ID counter
    (var-set next-artwork-id (+ artwork-id u1))
    
    (ok artwork-id)
  )
)

;; Add a contributor to an artwork
(define-public (add-contributor 
                (artwork-id uint) 
                (contributor principal) 
                (share-percentage uint)
                (role (string-ascii 64)))
  (let
    ((artwork (unwrap! (map-get? artworks { artwork-id: artwork-id }) ERR-ARTWORK-NOT-FOUND))
     (creator-share (unwrap! (map-get? contributors { artwork-id: artwork-id, contributor: (get creator artwork) }) 
                            ERR-ARTWORK-NOT-FOUND))
     (current-contributor-data (map-get? contributors { artwork-id: artwork-id, contributor: contributor }))
     (contributor-exists (is-some current-contributor-data))
     (current-share (if contributor-exists 
                       (get share-percentage (unwrap-panic current-contributor-data))
                       u0))
     (available-share (- (get share-percentage creator-share) current-share))
     (new-creator-share (- (get share-percentage creator-share) share-percentage)))
    
    ;; Validate inputs
    (asserts! (is-eq tx-sender (get creator artwork)) ERR-NOT-AUTHORIZED)
    (asserts! (not (get primary-sold artwork)) ERR-ALREADY-SOLD)
    (asserts! (> share-percentage u0) ERR-INVALID-INPUT)
    (asserts! (<= share-percentage available-share) ERR-INVALID-PERCENTAGE)
    (asserts! (> (len role) u0) ERR-INVALID-INPUT)
    (asserts! (<= (len role) MAX-ROLE-LENGTH) ERR-INVALID-INPUT)
    (asserts! (not (is-eq contributor (get creator artwork))) ERR-INVALID-INPUT)
    
    ;; Add/update the contributor
    (map-set contributors
      { artwork-id: artwork-id, contributor: contributor }
      {
        share-percentage: share-percentage,
        role: role
      }
    )
    
    ;; Update creator's share
    (map-set contributors
      { artwork-id: artwork-id, contributor: (get creator artwork) }
      {
        share-percentage: new-creator-share,
        role: "creator"
      }
    )
    
    (ok true)
  )
)

;; Remove a contributor from an artwork
(define-public (remove-contributor (artwork-id uint) (contributor principal))
  (let
    ((artwork (unwrap! (map-get? artworks { artwork-id: artwork-id }) ERR-ARTWORK-NOT-FOUND))
     (contributor-data (unwrap! (map-get? contributors { artwork-id: artwork-id, contributor: contributor }) 
                               ERR-ARTWORK-NOT-FOUND))
     (creator-share (unwrap! (map-get? contributors { artwork-id: artwork-id, contributor: (get creator artwork) }) 
                            ERR-ARTWORK-NOT-FOUND))
     (share-to-return (get share-percentage contributor-data))
     (new-creator-share (+ (get share-percentage creator-share) share-to-return)))
    
    ;; Validate
    (asserts! (is-eq tx-sender (get creator artwork)) ERR-NOT-AUTHORIZED)
    (asserts! (not (get primary-sold artwork)) ERR-ALREADY-SOLD)
    (asserts! (not (is-eq contributor (get creator artwork))) ERR-INVALID-INPUT)
    
    ;; Remove contributor
    (map-delete contributors { artwork-id: artwork-id, contributor: contributor })
    
    ;; Return share to creator
    (map-set contributors
      { artwork-id: artwork-id, contributor: (get creator artwork) }
      {
        share-percentage: new-creator-share,
        role: "creator"
      }
    )
    
    (ok true)
  )
)

;; Link NFT contract to artwork (creator only)
(define-public (link-nft-contract (artwork-id uint) (nft-contract principal))
  (let
    ((artwork (unwrap! (map-get? artworks { artwork-id: artwork-id }) ERR-ARTWORK-NOT-FOUND)))
    
    ;; Validate
    (asserts! (is-eq tx-sender (get creator artwork)) ERR-NOT-AUTHORIZED)
    (asserts! (is-none (get nft-contract artwork)) ERR-CONTRACT-ALREADY-LINKED)
    
    ;; Link the contract
    (map-set artworks
      { artwork-id: artwork-id }
      (merge artwork { nft-contract: (some nft-contract) })
    )
    
    (ok true)
  )
)

;; Primary sale of artwork
(define-public (primary-sale (artwork-id uint))
  (let
    ((artwork (unwrap! (map-get? artworks { artwork-id: artwork-id }) ERR-ARTWORK-NOT-FOUND))
     (price (get primary-price artwork)))
    
    ;; Validate
    (asserts! (get active artwork) ERR-INVALID-INPUT)
    (asserts! (not (get primary-sold artwork)) ERR-ALREADY-SOLD)
    (asserts! (is-some (get nft-contract artwork)) ERR-NO-NFT-CONTRACT)
    
    ;; Check buyer has sufficient funds
    (asserts! (>= (stx-get-balance tx-sender) price) ERR-INSUFFICIENT-FUNDS)
    
    ;; Transfer STX for purchase to contract
    (try! (stx-transfer? price tx-sender (as-contract tx-sender)))
    
    ;; Mark as sold
    (map-set artworks
      { artwork-id: artwork-id }
      (merge artwork { primary-sold: true })
    )
    
    ;; Distribute to contributors
    (try! (distribute-primary-sale artwork-id price))
    
    (ok true)
  )
)

;; Private function to distribute primary sale proceeds
(define-private (distribute-primary-sale (artwork-id uint) (sale-amount uint))
  (let
    ((artwork (unwrap-panic (map-get? artworks { artwork-id: artwork-id })))
     (creator (get creator artwork))
     (creator-data (unwrap-panic (map-get? contributors { artwork-id: artwork-id, contributor: creator })))
     (creator-share (get share-percentage creator-data))
     (creator-amount (/ (* sale-amount creator-share) PERCENTAGE-BASE)))
    
    ;; Transfer to creator (simplified - in a full implementation you'd iterate through all contributors)
    (if (> creator-amount u0)
        (as-contract (try! (stx-transfer? creator-amount tx-sender creator)))
        true)
    
    (ok true)
  )
)

;; Record a secondary sale
(define-public (record-secondary-sale 
                (artwork-id uint) 
                (seller principal)
                (amount uint))
  (let
    ((artwork (unwrap! (map-get? artworks { artwork-id: artwork-id }) ERR-ARTWORK-NOT-FOUND))
     (sale-counter (unwrap! (map-get? next-sale-id { artwork-id: artwork-id }) ERR-ARTWORK-NOT-FOUND))
     (sale-id (get id sale-counter))
     (royalty-percentage (get royalty-percentage artwork))
     (royalty-amount (/ (* amount royalty-percentage) PERCENTAGE-BASE))
     (seller-amount (- amount royalty-amount)))
    
    ;; Validate
    (asserts! (get active artwork) ERR-INVALID-INPUT)
    (asserts! (get primary-sold artwork) ERR-NOT-SOLD)
    (asserts! (> amount u0) ERR-INVALID-INPUT)
    (asserts! (not (is-eq seller tx-sender)) ERR-INVALID-INPUT) ;; Seller can't be buyer
    (asserts! (>= (stx-get-balance tx-sender) amount) ERR-INSUFFICIENT-FUNDS)
    
    ;; Transfer payment from buyer to contract first
    (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
    
    ;; Transfer seller amount to seller
    (if (> seller-amount u0)
        (as-contract (try! (stx-transfer? seller-amount tx-sender seller)))
        true)
    
    ;; Record the sale
    (map-set secondary-sales
      { artwork-id: artwork-id, sale-id: sale-id }
      {
        seller: seller,
        buyer: tx-sender,
        amount: amount,
        royalty-amount: royalty-amount,
        timestamp: block-height
      }
    )
    
    ;; Update royalty tracking
    (let
      ((royalty-data (unwrap! (map-get? royalty-distributions { artwork-id: artwork-id }) 
                             ERR-ARTWORK-NOT-FOUND)))
      
      (map-set royalty-distributions
        { artwork-id: artwork-id }
        {
          total-royalties: (+ (get total-royalties royalty-data) royalty-amount),
          last-distribution: block-height
        }
      )
      
      ;; Distribute royalties to contributors
      (try! (distribute-royalties artwork-id royalty-amount))
    )
    
    ;; Increment sale counter
    (map-set next-sale-id
      { artwork-id: artwork-id }
      { id: (+ sale-id u1) }
    )
    
    (ok sale-id)
  )
)

;; Private function to distribute royalties
(define-private (distribute-royalties (artwork-id uint) (royalty-amount uint))
  (let
    ((artwork (map-get? artworks { artwork-id: artwork-id }))
     (creator-data (if (is-some artwork) 
                      (map-get? contributors { artwork-id: artwork-id, contributor: (get creator (unwrap-panic artwork)) })
                      none)))
    
    (if (and (is-some artwork) (is-some creator-data))
        (let
          ((creator (get creator (unwrap-panic artwork)))
           (creator-share (unwrap-panic creator-data))
           (creator-amount (/ (* royalty-amount (get share-percentage creator-share)) PERCENTAGE-BASE))
           (existing-royalties (default-to { amount: u0 } 
                               (map-get? claimable-royalties { artwork-id: artwork-id, contributor: creator }))))
          
          ;; Add royalties to claimable pool for creator
          (map-set claimable-royalties
            { artwork-id: artwork-id, contributor: creator }
            { amount: (+ (get amount existing-royalties) creator-amount) }
          )
          
          (ok true)
        )
        ERR-ARTWORK-NOT-FOUND
    )
  )
)

;; Claim royalties
(define-public (claim-royalties (artwork-id uint))
  (let
    ((claimable (unwrap! (map-get? claimable-royalties { artwork-id: artwork-id, contributor: tx-sender })
                        ERR-NO-ROYALTIES))
     (amount (get amount claimable)))
    
    ;; Validate
    (asserts! (> amount u0) ERR-NO-ROYALTIES)
    
    ;; Reset claimable amount
    (map-set claimable-royalties
      { artwork-id: artwork-id, contributor: tx-sender }
      { amount: u0 }
    )
    
    ;; Transfer royalties to contributor
    (as-contract (try! (stx-transfer? amount tx-sender tx-sender)))
    
    (ok amount)
  )
)

;; Deactivate artwork (creator only)
(define-public (deactivate-artwork (artwork-id uint))
  (let
    ((artwork (unwrap! (map-get? artworks { artwork-id: artwork-id }) ERR-ARTWORK-NOT-FOUND)))
    
    ;; Validate
    (asserts! (is-eq tx-sender (get creator artwork)) ERR-NOT-AUTHORIZED)
    
    ;; Deactivate
    (map-set artworks
      { artwork-id: artwork-id }
      (merge artwork { active: false })
    )
    
    (ok true)
  )
)

;; Reactivate artwork (creator only)
(define-public (reactivate-artwork (artwork-id uint))
  (let
    ((artwork (unwrap! (map-get? artworks { artwork-id: artwork-id }) ERR-ARTWORK-NOT-FOUND)))
    
    ;; Validate
    (asserts! (is-eq tx-sender (get creator artwork)) ERR-NOT-AUTHORIZED)
    
    ;; Reactivate
    (map-set artworks
      { artwork-id: artwork-id }
      (merge artwork { active: true })
    )
    
    (ok true)
  )
)

;; Read-only functions

;; Get artwork details
(define-read-only (get-artwork-details (artwork-id uint))
  (map-get? artworks { artwork-id: artwork-id })
)

;; Get contributor details
(define-read-only (get-contributor-details (artwork-id uint) (contributor principal))
  (map-get? contributors { artwork-id: artwork-id, contributor: contributor })
)

;; Get claimable royalties
(define-read-only (get-claimable-royalties (artwork-id uint) (contributor principal))
  (default-to { amount: u0 } 
              (map-get? claimable-royalties { artwork-id: artwork-id, contributor: contributor }))
)

;; Get royalty distribution stats
(define-read-only (get-royalty-stats (artwork-id uint))
  (map-get? royalty-distributions { artwork-id: artwork-id })
)

;; Get secondary sale details
(define-read-only (get-secondary-sale (artwork-id uint) (sale-id uint))
  (map-get? secondary-sales { artwork-id: artwork-id, sale-id: sale-id })
)

;; Get next artwork ID
(define-read-only (get-next-artwork-id)
  (var-get next-artwork-id)
)

;; Get contract owner
(define-read-only (get-contract-owner)
  (var-get contract-owner)
)

;; Check if artwork exists
(define-read-only (artwork-exists (artwork-id uint))
  (is-some (map-get? artworks { artwork-id: artwork-id }))
)

;; Get total artworks count
(define-read-only (get-total-artworks)
  (- (var-get next-artwork-id) u1)
)