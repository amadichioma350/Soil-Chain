;; Soil Carbon Sequestration Tracker Smart Contract
;; A comprehensive system for tracking and incentivizing soil carbon sequestration

;; Constants and Error Codes
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_NOT_AUTHORIZED (err u100))
(define-constant ERR_LAND_NOT_FOUND (err u101))
(define-constant ERR_LAND_ALREADY_EXISTS (err u102))
(define-constant ERR_INVALID_MEASUREMENT (err u103))
(define-constant ERR_MEASUREMENT_NOT_FOUND (err u104))
(define-constant ERR_VERIFIER_NOT_FOUND (err u105))
(define-constant ERR_ALREADY_VERIFIED (err u106))
(define-constant ERR_INSUFFICIENT_BALANCE (err u107))
(define-constant ERR_INVALID_TIMEFRAME (err u108))
(define-constant ERR_REWARD_CALCULATION_FAILED (err u109))
(define-constant ERR_INVALID_COORDINATES (err u110))

;; Minimum carbon sequestration rate for rewards (tons CO2/hectare/year)
(define-constant MIN_SEQUESTRATION_RATE u5)
(define-constant REWARD_PER_TON u1000) ;; STX micro-tokens per ton CO2 sequestered
(define-constant VERIFICATION_REWARD u50) ;; STX micro-tokens for verifiers

;; Data Variables
(define-data-var next-land-id uint u1)
(define-data-var next-measurement-id uint u1)
(define-data-var total-carbon-sequestered uint u0)
(define-data-var contract-balance uint u0)

;; Maps for storing data
(define-map land-registry
    { land-id: uint }
    {
        owner: principal,
        latitude: int,
        longitude: int,
        area-hectares: uint,
        land-type: (string-ascii 50),
        registration-date: uint,
        active: bool
    }
)

(define-map carbon-measurements
    { measurement-id: uint }
    {
        land-id: uint,
        measurer: principal,
        carbon-content: uint, ;; in tons CO2 equivalent per hectare
        measurement-date: uint,
        measurement-method: (string-ascii 100),
        verified: bool,
        verifier: (optional principal),
        verification-date: (optional uint)
    }
)

(define-map authorized-verifiers
    { verifier: principal }
    {
        authorized: bool,
        verification-count: uint,
        total-rewards: uint
    }
)

(define-map land-carbon-history
    { land-id: uint, measurement-date: uint }
    { carbon-content: uint }
)

(define-map owner-rewards
    { owner: principal }
    {
        total-rewards: uint,
        last-claim-date: uint,
        pending-rewards: uint
    }
)

;; Private Functions

;; Helper function to get minimum of two values
(define-private (min-uint (a uint) (b uint))
    (if (<= a b) a b))

;; Helper function to get maximum of two values
(define-private (max-uint (a uint) (b uint))
    (if (>= a b) a b))

;; Validate string input to prevent malicious content
(define-private (validate-string (input (string-ascii 100)) (max-len uint))
    (and (<= (len input) max-len) (> (len input) u0)))

;; Validate land type string
(define-private (validate-land-type (land-type (string-ascii 50)))
    (and (validate-string land-type u50)
         (or (is-eq land-type "agricultural")
             (is-eq land-type "forest")
             (is-eq land-type "grassland")
             (is-eq land-type "wetland")
             (is-eq land-type "mixed"))))

;; Validate measurement method string
(define-private (validate-measurement-method (method (string-ascii 100)))
    (and (validate-string method u100)
         (or (is-eq method "soil-sampling")
             (is-eq method "remote-sensing")
             (is-eq method "laboratory-analysis")
             (is-eq method "field-measurement")
             (is-eq method "drone-survey"))))

;; Validate land ID exists and is active
(define-private (validate-land-id (land-id uint))
    (match (map-get? land-registry { land-id: land-id })
        land-data (and (get active land-data) true)
        false))

;; Validate measurement ID exists
(define-private (validate-measurement-id (measurement-id uint))
    (is-some (map-get? carbon-measurements { measurement-id: measurement-id })))

;; Validate principal is not zero address
(define-private (validate-principal (addr principal))
    (not (is-eq addr 'ST000000000000000000002AMW42H)))

;; Sanitize and validate amount
(define-private (validate-amount (amount uint))
    (and (> amount u0) (<= amount u1000000000000))) ;; Max 1 trillion micro-STX

;; Calculate carbon sequestration rate between two measurements
(define-private (calculate-sequestration-rate (prev-carbon uint) (current-carbon uint) (time-diff uint))
    (let ((carbon-diff (if (> current-carbon prev-carbon)
                          (- current-carbon prev-carbon)
                          u0)))
        (if (> time-diff u0)
            (/ (* carbon-diff u365) time-diff) ;; Annualized rate
            u0)))

;; Get the latest measurement for a land parcel
(define-private (get-latest-measurement (land-id uint))
    (let ((measurement-id (var-get next-measurement-id)))
        (fold check-measurement-for-land 
              (list measurement-id) 
              (some { measurement-id: u0, carbon-content: u0, measurement-date: u0 }))))

(define-private (check-measurement-for-land (current-id uint) (best-match (optional { measurement-id: uint, carbon-content: uint, measurement-date: uint })))
    (match (map-get? carbon-measurements { measurement-id: current-id })
        measurement 
        (if (is-eq (get land-id measurement) (get land-id measurement))
            (match best-match
                existing-best
                (if (> (get measurement-date measurement) (get measurement-date existing-best))
                    (some { 
                        measurement-id: current-id,
                        carbon-content: (get carbon-content measurement),
                        measurement-date: (get measurement-date measurement)
                    })
                    best-match)
                (some { 
                    measurement-id: current-id,
                    carbon-content: (get carbon-content measurement),
                    measurement-date: (get measurement-date measurement)
                }))
            best-match)
        best-match))

;; Validate coordinates (simplified validation)
(define-private (valid-coordinates? (lat int) (lng int))
    (and (and (>= lat -90000000) (<= lat 90000000))
         (and (>= lng -180000000) (<= lng 180000000))))

;; Public Functions

;; Register a new land parcel
(define-public (register-land (latitude int) (longitude int) (area-hectares uint) (land-type (string-ascii 50)))
    (let ((land-id (var-get next-land-id))
          (validated-land-type land-type))
        (asserts! (valid-coordinates? latitude longitude) ERR_INVALID_COORDINATES)
        (asserts! (> area-hectares u0) ERR_INVALID_MEASUREMENT)
        (asserts! (<= area-hectares u1000000) ERR_INVALID_MEASUREMENT) ;; Max 1M hectares
        (asserts! (validate-land-type validated-land-type) ERR_INVALID_MEASUREMENT)
        (asserts! (is-none (map-get? land-registry { land-id: land-id })) ERR_LAND_ALREADY_EXISTS)
        
        (map-set land-registry 
            { land-id: land-id }
            {
                owner: tx-sender,
                latitude: latitude,
                longitude: longitude,
                area-hectares: area-hectares,
                land-type: validated-land-type,
                registration-date: block-height,
                active: true
            })
        
        (var-set next-land-id (+ land-id u1))
        (ok land-id)))

;; Record a carbon measurement
(define-public (record-measurement (land-id uint) (carbon-content uint) (measurement-method (string-ascii 100)))
    (let ((measurement-id (var-get next-measurement-id))
          (validated-land-id land-id)
          (validated-method measurement-method)
          (land-data (unwrap! (map-get? land-registry { land-id: validated-land-id }) ERR_LAND_NOT_FOUND)))
        
        (asserts! (validate-land-id validated-land-id) ERR_LAND_NOT_FOUND)
        (asserts! (validate-measurement-method validated-method) ERR_INVALID_MEASUREMENT)
        (asserts! (is-eq (get owner land-data) tx-sender) ERR_NOT_AUTHORIZED)
        (asserts! (get active land-data) ERR_LAND_NOT_FOUND)
        (asserts! (> carbon-content u0) ERR_INVALID_MEASUREMENT)
        (asserts! (<= carbon-content u10000) ERR_INVALID_MEASUREMENT) ;; Max 10k tons per hectare
        
        ;; Store the measurement
        (map-set carbon-measurements 
            { measurement-id: measurement-id }
            {
                land-id: validated-land-id,
                measurer: tx-sender,
                carbon-content: carbon-content,
                measurement-date: block-height,
                measurement-method: validated-method,
                verified: false,
                verifier: none,
                verification-date: none
            })
        
        ;; Store in history for easy retrieval
        (map-set land-carbon-history
            { land-id: validated-land-id, measurement-date: block-height }
            { carbon-content: carbon-content })
        
        (var-set next-measurement-id (+ measurement-id u1))
        (ok measurement-id)))

;; Authorize a verifier
(define-public (authorize-verifier (verifier-principal principal))
    (let ((validated-verifier verifier-principal))
        (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_NOT_AUTHORIZED)
        (asserts! (validate-principal validated-verifier) ERR_VERIFIER_NOT_FOUND)
        (asserts! (not (is-eq validated-verifier CONTRACT_OWNER)) ERR_NOT_AUTHORIZED)
        
        (map-set authorized-verifiers
            { verifier: validated-verifier }
            {
                authorized: true,
                verification-count: u0,
                total-rewards: u0
            })
        (ok true)))

;; Verify a measurement
(define-public (verify-measurement (measurement-id uint))
    (let ((validated-measurement-id measurement-id)
          (measurement (unwrap! (map-get? carbon-measurements { measurement-id: validated-measurement-id }) ERR_MEASUREMENT_NOT_FOUND))
          (verifier-data (unwrap! (map-get? authorized-verifiers { verifier: tx-sender }) ERR_VERIFIER_NOT_FOUND)))
        
        (asserts! (validate-measurement-id validated-measurement-id) ERR_MEASUREMENT_NOT_FOUND)
        (asserts! (get authorized verifier-data) ERR_NOT_AUTHORIZED)
        (asserts! (not (get verified measurement)) ERR_ALREADY_VERIFIED)
        (asserts! (not (is-eq (get measurer measurement) tx-sender)) ERR_NOT_AUTHORIZED) ;; Can't verify own measurement
        
        ;; Update measurement as verified
        (map-set carbon-measurements
            { measurement-id: validated-measurement-id }
            (merge measurement {
                verified: true,
                verifier: (some tx-sender),
                verification-date: (some block-height)
            }))
        
        ;; Update verifier stats
        (map-set authorized-verifiers
            { verifier: tx-sender }
            (merge verifier-data {
                verification-count: (+ (get verification-count verifier-data) u1),
                total-rewards: (+ (get total-rewards verifier-data) VERIFICATION_REWARD)
            }))
        
        ;; Update total carbon sequestered
        (var-set total-carbon-sequestered 
                 (+ (var-get total-carbon-sequestered) (get carbon-content measurement)))
        
        (ok true)))

;; Get baseline carbon measurement (first verified measurement for a land parcel)
(define-private (get-baseline-measurement (land-id uint))
    (let ((current-id u1)
          (max-id (var-get next-measurement-id)))
        (fold check-for-baseline
              (list u1 u2 u3 u4 u5 u6 u7 u8 u9 u10 u11 u12 u13 u14 u15 u16 u17 u18 u19 u20)
              { land-id: land-id, earliest-id: u0, earliest-date: u999999999, carbon-content: u0 })))

;; Find the earliest verified measurement for a specific land
(define-private (check-for-baseline 
                 (measurement-id uint) 
                 (accumulator { land-id: uint, earliest-id: uint, earliest-date: uint, carbon-content: uint }))
    (match (map-get? carbon-measurements { measurement-id: measurement-id })
        measurement
        (if (and (is-eq (get land-id measurement) (get land-id accumulator))
                 (get verified measurement)
                 (< (get measurement-date measurement) (get earliest-date accumulator)))
            { 
                land-id: (get land-id accumulator),
                earliest-id: measurement-id,
                earliest-date: (get measurement-date measurement),
                carbon-content: (get carbon-content measurement)
            }
            accumulator)
        accumulator))

;; Get latest verified measurement for a land parcel
(define-private (get-latest-verified-measurement (land-id uint))
    (fold check-for-latest
          (list u1 u2 u3 u4 u5 u6 u7 u8 u9 u10 u11 u12 u13 u14 u15 u16 u17 u18 u19 u20)
          { land-id: land-id, latest-id: u0, latest-date: u0, carbon-content: u0 }))

;; Find the latest verified measurement for a specific land
(define-private (check-for-latest 
                 (measurement-id uint) 
                 (accumulator { land-id: uint, latest-id: uint, latest-date: uint, carbon-content: uint }))
    (match (map-get? carbon-measurements { measurement-id: measurement-id })
        measurement
        (if (and (is-eq (get land-id measurement) (get land-id accumulator))
                 (get verified measurement)
                 (> (get measurement-date measurement) (get latest-date accumulator)))
            { 
                land-id: (get land-id accumulator),
                latest-id: measurement-id,
                latest-date: (get measurement-date measurement),
                carbon-content: (get carbon-content measurement)
            }
            accumulator)
        accumulator))

;; Calculate sequestration rate between two points in time
(define-private (calculate-annual-sequestration-rate 
                 (baseline-carbon uint) 
                 (current-carbon uint) 
                 (baseline-date uint) 
                 (current-date uint))
    (let ((time-diff-blocks (if (> current-date baseline-date) 
                               (- current-date baseline-date) 
                               u0))
          (time-diff-years (if (> time-diff-blocks u0)
                              (/ time-diff-blocks u52560) ;; Approximate blocks per year (10 min blocks)
                              u1))) ;; Prevent division by zero
        (if (and (> time-diff-years u0) (> current-carbon baseline-carbon))
            (/ (- current-carbon baseline-carbon) time-diff-years)
            u0)))

;; Calculate quality multiplier based on land age and basic metrics
(define-private (calculate-quality-multiplier (land-id uint))
    (let ((land-data (unwrap-panic (map-get? land-registry { land-id: land-id })))
          (registration-date (get registration-date land-data))
          (time-since-registration (- block-height registration-date))
          (age-bonus (min-uint u25 (/ time-since-registration u5256)))) ;; Up to 25% for land age
        ;; Base multiplier of 100%, plus age bonus
        (+ u100 age-bonus)))

;; Count verified measurements for a land parcel (simplified)
(define-private (count-verified-measurements (land-id uint))
    (fold count-measurements-for-land 
          (list u1 u2 u3 u4 u5 u6 u7 u8 u9 u10 u11 u12 u13 u14 u15 u16 u17 u18 u19 u20)
          { land-id: land-id, count: u0 }))

(define-private (count-measurements-for-land 
                 (measurement-id uint) 
                 (accumulator { land-id: uint, count: uint }))
    (match (map-get? carbon-measurements { measurement-id: measurement-id })
        measurement
        (if (and (is-eq (get land-id measurement) (get land-id accumulator))
                 (get verified measurement))
            { land-id: (get land-id accumulator), count: (+ (get count accumulator) u1) }
            accumulator)
        accumulator))

;; Calculate ecosystem service bonuses based on land type
(define-private (calculate-ecosystem-bonus (land-type (string-ascii 50)) (sequestration-rate uint))
    (let ((base-bonus (if (is-eq land-type "forest") 
                         u150      ;; 50% bonus for forests
                         (if (is-eq land-type "wetland") 
                             u125  ;; 25% bonus for wetlands
                             (if (is-eq land-type "grassland") 
                                 u110  ;; 10% bonus for grasslands
                                 (if (is-eq land-type "agricultural") 
                                     u105  ;; 5% bonus for sustainable agriculture
                                     u100)))))) ;; No bonus for mixed or other types
        ;; Additional bonus for high sequestration rates
        (if (>= sequestration-rate (* MIN_SEQUESTRATION_RATE u2))
            (+ base-bonus u20) ;; Extra 20% for high performance
            base-bonus)))

;; Advanced reward calculation with baseline comparison and time-based analysis
(define-public (calculate-rewards (land-id uint))
    (let ((land-data (unwrap! (map-get? land-registry { land-id: land-id }) ERR_LAND_NOT_FOUND))
          (owner (get owner land-data))
          (area (get area-hectares land-data))
          (land-type (get land-type land-data)))
        
        (asserts! (validate-land-id land-id) ERR_LAND_NOT_FOUND)
        (asserts! (get active land-data) ERR_LAND_NOT_FOUND)
        
        ;; Get baseline and latest measurements
        (let ((baseline-measurement (get-baseline-measurement land-id))
              (latest-measurement (get-latest-verified-measurement land-id)))
            
            ;; Ensure we have both baseline and current measurements
            (asserts! (> (get earliest-id baseline-measurement) u0) ERR_MEASUREMENT_NOT_FOUND)
            (asserts! (> (get latest-id latest-measurement) u0) ERR_MEASUREMENT_NOT_FOUND)
            (asserts! (not (is-eq (get earliest-id baseline-measurement) 
                                  (get latest-id latest-measurement))) ERR_INVALID_TIMEFRAME)
            
            ;; Calculate sequestration metrics
            (let ((baseline-carbon (get carbon-content baseline-measurement))
                  (current-carbon (get carbon-content latest-measurement))
                  (baseline-date (get earliest-date baseline-measurement))
                  (current-date (get latest-date latest-measurement))
                  (annual-sequestration-rate (calculate-annual-sequestration-rate 
                                               baseline-carbon current-carbon 
                                               baseline-date current-date)))
                
                ;; Only reward positive sequestration above minimum threshold
                (asserts! (>= annual-sequestration-rate MIN_SEQUESTRATION_RATE) ERR_INVALID_MEASUREMENT)
                
                ;; Calculate reward components
                (let ((base-carbon-reward (* annual-sequestration-rate area REWARD_PER_TON))
                      (quality-multiplier (calculate-quality-multiplier land-id))
                      (ecosystem-bonus (calculate-ecosystem-bonus land-type annual-sequestration-rate))
                      (time-factor (min-uint u200 (max-uint u50 (/ (- current-date baseline-date) u2628)))) ;; Time-based factor (50% to 200%)
                      
                      ;; Final reward calculation with all multipliers
                      (total-reward (/ (* base-carbon-reward 
                                         quality-multiplier 
                                         ecosystem-bonus 
                                         time-factor) 
                                      u1000000))) ;; Normalize the multipliers
                    
                    ;; Update owner rewards
                    (let ((current-rewards (default-to 
                                            { total-rewards: u0, last-claim-date: u0, pending-rewards: u0 }
                                            (map-get? owner-rewards { owner: owner }))))
                        
                        (map-set owner-rewards
                            { owner: owner }
                            (merge current-rewards {
                                pending-rewards: (+ (get pending-rewards current-rewards) total-reward),
                                last-claim-date: block-height
                            }))
                        
                        (ok { 
                            reward-amount: total-reward,
                            sequestration-rate: annual-sequestration-rate,
                            baseline-carbon: baseline-carbon,
                            current-carbon: current-carbon,
                            quality-multiplier: quality-multiplier,
                            ecosystem-bonus: ecosystem-bonus,
                            time-factor: time-factor
                        })))))))

;; Claim pending rewards
(define-public (claim-rewards)
    (let ((reward-data (unwrap! (map-get? owner-rewards { owner: tx-sender }) ERR_INSUFFICIENT_BALANCE))
          (pending (get pending-rewards reward-data)))
        
        (asserts! (> pending u0) ERR_INSUFFICIENT_BALANCE)
        (asserts! (>= (var-get contract-balance) pending) ERR_INSUFFICIENT_BALANCE)
        
        ;; Transfer rewards to owner
        (try! (stx-transfer? pending (as-contract tx-sender) tx-sender))
        
        ;; Update reward data
        (map-set owner-rewards
            { owner: tx-sender }
            (merge reward-data {
                total-rewards: (+ (get total-rewards reward-data) pending),
                last-claim-date: block-height,
                pending-rewards: u0
            }))
        
        ;; Update contract balance
        (var-set contract-balance (- (var-get contract-balance) pending))
        
        (ok pending)))

;; Fund the contract for rewards
(define-public (fund-contract (amount uint))
    (let ((validated-amount amount))
        (asserts! (validate-amount validated-amount) ERR_INVALID_MEASUREMENT)
        (asserts! (> validated-amount u0) ERR_INVALID_MEASUREMENT)
        
        (try! (stx-transfer? validated-amount tx-sender (as-contract tx-sender)))
        (var-set contract-balance (+ (var-get contract-balance) validated-amount))
        (ok validated-amount)))

;; Deactivate a land parcel
(define-public (deactivate-land (land-id uint))
    (let ((validated-land-id land-id)
          (land-data (unwrap! (map-get? land-registry { land-id: validated-land-id }) ERR_LAND_NOT_FOUND)))
        (asserts! (validate-land-id validated-land-id) ERR_LAND_NOT_FOUND)
        (asserts! (is-eq (get owner land-data) tx-sender) ERR_NOT_AUTHORIZED)
        (asserts! (get active land-data) ERR_LAND_NOT_FOUND) ;; Already inactive
        
        (map-set land-registry
            { land-id: validated-land-id }
            (merge land-data { active: false }))
        
        (ok true)))

;; Read-only functions

;; Get land information
(define-read-only (get-land-info (land-id uint))
    (map-get? land-registry { land-id: land-id }))

;; Get measurement information
(define-read-only (get-measurement-info (measurement-id uint))
    (map-get? carbon-measurements { measurement-id: measurement-id }))

;; Get verifier information
(define-read-only (get-verifier-info (verifier principal))
    (map-get? authorized-verifiers { verifier: verifier }))

;; Get owner rewards
(define-read-only (get-owner-rewards (owner principal))
    (map-get? owner-rewards { owner: owner }))

;; Get contract statistics
(define-read-only (get-contract-stats)
    {
        total-lands: (- (var-get next-land-id) u1),
        total-measurements: (- (var-get next-measurement-id) u1),
        total-carbon-sequestered: (var-get total-carbon-sequestered),
        contract-balance: (var-get contract-balance)
    })

;; Check if coordinates are within a specific region (example: within 1000km radius)
(define-read-only (lands-in-region (center-lat int) (center-lng int) (radius-km uint))
    (let ((lands-list (list)))
        ;; This would require iteration through all lands
        ;; For brevity, returning empty list - in practice, implement proper geo-filtering
        lands-list))

;; Get detailed sequestration analysis for a land parcel
(define-read-only (get-sequestration-analysis (land-id uint))
    (match (map-get? land-registry { land-id: land-id })
        land-data
        (let ((baseline-measurement (get-baseline-measurement land-id))
              (latest-measurement (get-latest-verified-measurement land-id)))
            (if (and (> (get earliest-id baseline-measurement) u0)
                     (> (get latest-id latest-measurement) u0))
                (ok {
                    land-id: land-id,
                    baseline-carbon: (get carbon-content baseline-measurement),
                    current-carbon: (get carbon-content latest-measurement),
                    baseline-date: (get earliest-date baseline-measurement),
                    current-date: (get latest-date latest-measurement),
                    annual-sequestration-rate: (calculate-annual-sequestration-rate 
                                                (get carbon-content baseline-measurement)
                                                (get carbon-content latest-measurement)
                                                (get earliest-date baseline-measurement)
                                                (get latest-date latest-measurement)),
                    total-measurements: (get count (count-verified-measurements land-id)),
                    quality-score: (calculate-quality-multiplier land-id),
                    ecosystem-bonus: (calculate-ecosystem-bonus (get land-type land-data) 
                                                               (calculate-annual-sequestration-rate 
                                                                (get carbon-content baseline-measurement)
                                                                (get carbon-content latest-measurement)
                                                                (get earliest-date baseline-measurement)
                                                                (get latest-date latest-measurement)))
                })
                ERR_MEASUREMENT_NOT_FOUND))
        ERR_LAND_NOT_FOUND))

;; Calculate potential rewards without updating state (read-only)
(define-read-only (estimate-rewards (land-id uint))
    (match (map-get? land-registry { land-id: land-id })
        land-data
        (let ((baseline-measurement (get-baseline-measurement land-id))
              (latest-measurement (get-latest-verified-measurement land-id))
              (area (get area-hectares land-data))
              (land-type (get land-type land-data)))
            
            (if (and (> (get earliest-id baseline-measurement) u0)
                     (> (get latest-id latest-measurement) u0)
                     (not (is-eq (get earliest-id baseline-measurement) 
                                 (get latest-id latest-measurement))))
                (let ((baseline-carbon (get carbon-content baseline-measurement))
                      (current-carbon (get carbon-content latest-measurement))
                      (baseline-date (get earliest-date baseline-measurement))
                      (current-date (get latest-date latest-measurement))
                      (annual-sequestration-rate (calculate-annual-sequestration-rate 
                                                   baseline-carbon current-carbon 
                                                   baseline-date current-date)))
                    
                    (if (>= annual-sequestration-rate MIN_SEQUESTRATION_RATE)
                        (let ((base-carbon-reward (* annual-sequestration-rate area REWARD_PER_TON))
                              (quality-multiplier (calculate-quality-multiplier land-id))
                              (ecosystem-bonus (calculate-ecosystem-bonus land-type annual-sequestration-rate))
                              (time-factor (min-uint u200 (max-uint u50 (/ (- current-date baseline-date) u2628))))
                              (estimated-reward (/ (* base-carbon-reward 
                                                     quality-multiplier 
                                                     ecosystem-bonus 
                                                     time-factor) 
                                                  u1000000)))
                            (ok estimated-reward))
                        (ok u0)))
                ERR_MEASUREMENT_NOT_FOUND))
        ERR_LAND_NOT_FOUND))

;; Emergency functions (only owner)
(define-public (emergency-withdraw (amount uint))
    (begin
        (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_NOT_AUTHORIZED)
        (asserts! (>= (var-get contract-balance) amount) ERR_INSUFFICIENT_BALANCE)
        (try! (as-contract (stx-transfer? amount tx-sender CONTRACT_OWNER)))
        (var-set contract-balance (- (var-get contract-balance) amount))
        (ok amount)))

;; Revoke verifier authorization
(define-public (revoke-verifier (verifier-principal principal))
    (let ((validated-verifier verifier-principal)
          (verifier-data (unwrap! (map-get? authorized-verifiers { verifier: validated-verifier }) ERR_VERIFIER_NOT_FOUND)))
        (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_NOT_AUTHORIZED)
        (asserts! (validate-principal validated-verifier) ERR_VERIFIER_NOT_FOUND)
        (asserts! (get authorized verifier-data) ERR_VERIFIER_NOT_FOUND) ;; Already revoked
        
        (map-set authorized-verifiers
            { verifier: validated-verifier }
            (merge verifier-data { authorized: false }))
        
        (ok true)))