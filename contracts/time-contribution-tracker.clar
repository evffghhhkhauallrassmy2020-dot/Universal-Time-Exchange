;; Universal Time Exchange - Time Contribution Tracker Contract
;; Records and verifies hours contributed across different skills and services

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-UNAUTHORIZED (err u100))
(define-constant ERR-INVALID-HOURS (err u101))
(define-constant ERR-INVALID-SKILL (err u102))
(define-constant ERR-INSUFFICIENT-BALANCE (err u103))
(define-constant ERR-CONTRIBUTION-NOT-FOUND (err u104))
(define-constant ERR-ALREADY-VERIFIED (err u105))
(define-constant ERR-SELF-VERIFICATION (err u106))
(define-constant ERR-INVALID-RATING (err u107))
(define-constant BASE-HOURS-MULTIPLIER u100) ;; Base multiplier for precision
(define-constant QUALITY-BONUS-MULTIPLIER u120) ;; 20% bonus for quality
(define-constant MUTUAL-AID-BONUS-MULTIPLIER u150) ;; 50% bonus for mutual aid
(define-constant COMMUNITY-SERVICE-BONUS-MULTIPLIER u125) ;; 25% bonus for community service
(define-constant MAX-RATING u5)
(define-constant MIN-HOURS u1)
(define-constant MAX-HOURS-PER-CONTRIBUTION u168) ;; 1 week maximum

;; Data Variables
(define-data-var next-contribution-id uint u1)
(define-data-var total-hours-contributed uint u0)
(define-data-var total-active-contributors uint u0)

;; Data Maps

;; User profiles and balances
(define-map user-profiles principal {
    time-credits: uint,
    total-hours-contributed: uint,
    total-hours-received: uint,
    contributions-count: uint,
    average-rating: uint,
    is-vulnerable-member: bool,
    registration-block: uint
})

;; Individual contribution records
(define-map contributions uint {
    contributor: principal,
    skill-category: (string-ascii 50),
    service-description: (string-ascii 200),
    hours-contributed: uint,
    recipient: (optional principal),
    is-community-service: bool,
    is-mutual-aid: bool,
    verification-status: (string-ascii 20),
    verifier: (optional principal),
    quality-rating: uint,
    contribution-block: uint,
    time-credits-earned: uint
})

;; Skill categories and their requirements
(define-map skill-categories (string-ascii 50) {
    is-active: bool,
    min-verification-rating: uint,
    total-hours-in-category: uint,
    contributors-count: uint
})

;; User skills and certifications
(define-map user-skills { user: principal, skill: (string-ascii 50) } {
    proficiency-level: uint, ;; 1-5 scale
    hours-practiced: uint,
    certifications: uint,
    last-activity-block: uint
})

;; Transfer requests and approvals
(define-map transfer-requests uint {
    from: principal,
    to: principal,
    amount: uint,
    purpose: (string-ascii 100),
    status: (string-ascii 20), ;; "pending", "approved", "rejected"
    created-block: uint
})

(define-data-var next-transfer-id uint u1)

;; Read-only functions

;; Get user profile information
(define-read-only (get-user-profile (user principal))
    (default-to {
        time-credits: u0,
        total-hours-contributed: u0,
        total-hours-received: u0,
        contributions-count: u0,
        average-rating: u0,
        is-vulnerable-member: false,
        registration-block: u0
    } (map-get? user-profiles user))
)

;; Get contribution details
(define-read-only (get-contribution (contribution-id uint))
    (map-get? contributions contribution-id)
)

;; Get skill category information
(define-read-only (get-skill-category (skill (string-ascii 50)))
    (map-get? skill-categories skill)
)

;; Get user skill proficiency
(define-read-only (get-user-skill (user principal) (skill (string-ascii 50)))
    (map-get? user-skills { user: user, skill: skill })
)

;; Calculate time credits for a contribution
(define-read-only (calculate-time-credits (hours uint) (is-quality-service bool) (is-mutual-aid bool) (is-community-service bool))
    (let (
        (base-credits (* hours BASE-HOURS-MULTIPLIER))
        (quality-credits (if is-quality-service (* hours QUALITY-BONUS-MULTIPLIER) base-credits))
        (mutual-aid-credits (if is-mutual-aid (* hours MUTUAL-AID-BONUS-MULTIPLIER) quality-credits))
        (final-credits (if is-community-service (* hours COMMUNITY-SERVICE-BONUS-MULTIPLIER) mutual-aid-credits))
    )
        (/ final-credits u100)
    )
)

;; Get total system statistics
(define-read-only (get-system-stats)
    {
        total-hours: (var-get total-hours-contributed),
        active-contributors: (var-get total-active-contributors),
        next-contribution-id: (var-get next-contribution-id)
    }
)

;; Get transfer request details
(define-read-only (get-transfer-request (request-id uint))
    (map-get? transfer-requests request-id)
)

;; Public functions

;; Register a new user profile
(define-public (register-user (is-vulnerable bool))
    (let (
        (caller tx-sender)
        (existing-profile (map-get? user-profiles caller))
    )
        (asserts! (is-none existing-profile) ERR-UNAUTHORIZED)
        (map-set user-profiles caller {
            time-credits: u0,
            total-hours-contributed: u0,
            total-hours-received: u0,
            contributions-count: u0,
            average-rating: u0,
            is-vulnerable-member: is-vulnerable,
            registration-block: stacks-block-height
        })
        (var-set total-active-contributors (+ (var-get total-active-contributors) u1))
        (ok true)
    )
)

;; Add a new skill category
(define-public (add-skill-category (skill (string-ascii 50)) (min-rating uint))
    (begin
        (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-UNAUTHORIZED)
        (asserts! (<= min-rating MAX-RATING) ERR-INVALID-RATING)
        (map-set skill-categories skill {
            is-active: true,
            min-verification-rating: min-rating,
            total-hours-in-category: u0,
            contributors-count: u0
        })
        (ok true)
    )
)

;; Record a time contribution
(define-public (record-contribution 
    (skill (string-ascii 50)) 
    (description (string-ascii 200)) 
    (hours uint) 
    (recipient (optional principal))
    (is-community-service bool)
    (is-mutual-aid bool)
)
    (let (
        (contributor tx-sender)
        (contribution-id (var-get next-contribution-id))
        (user-profile (unwrap! (map-get? user-profiles contributor) ERR-UNAUTHORIZED))
        (skill-category (map-get? skill-categories skill))
        (calculated-credits (calculate-time-credits hours false is-mutual-aid is-community-service))
    )
        ;; Validations
        (asserts! (>= hours MIN-HOURS) ERR-INVALID-HOURS)
        (asserts! (<= hours MAX-HOURS-PER-CONTRIBUTION) ERR-INVALID-HOURS)
        (asserts! (is-some skill-category) ERR-INVALID-SKILL)
        
        ;; Record the contribution
        (map-set contributions contribution-id {
            contributor: contributor,
            skill-category: skill,
            service-description: description,
            hours-contributed: hours,
            recipient: recipient,
            is-community-service: is-community-service,
            is-mutual-aid: is-mutual-aid,
            verification-status: "pending",
            verifier: none,
            quality-rating: u0,
            contribution-block: stacks-block-height,
            time-credits-earned: calculated-credits
        })
        
        ;; Update user profile
        (map-set user-profiles contributor (merge user-profile {
            time-credits: (+ (get time-credits user-profile) calculated-credits),
            total-hours-contributed: (+ (get total-hours-contributed user-profile) hours),
            contributions-count: (+ (get contributions-count user-profile) u1)
        }))
        
        ;; Update skill category stats
        (match skill-category category-info
            (map-set skill-categories skill (merge category-info {
                total-hours-in-category: (+ (get total-hours-in-category category-info) hours),
                contributors-count: (+ (get contributors-count category-info) u1)
            }))
            true
        )
        
        ;; Update user skill proficiency
        (let (
            (current-skill (default-to {
                proficiency-level: u1,
                hours-practiced: u0,
                certifications: u0,
                last-activity-block: u0
            } (map-get? user-skills { user: contributor, skill: skill })))
        )
            (map-set user-skills { user: contributor, skill: skill } (merge current-skill {
                hours-practiced: (+ (get hours-practiced current-skill) hours),
                last-activity-block: stacks-block-height
            }))
        )
        
        ;; Update global stats
        (var-set total-hours-contributed (+ (var-get total-hours-contributed) hours))
        (var-set next-contribution-id (+ contribution-id u1))
        
        (ok contribution-id)
    )
)

;; Verify a contribution
(define-public (verify-contribution (contribution-id uint) (rating uint))
    (let (
        (verifier tx-sender)
        (contribution (unwrap! (map-get? contributions contribution-id) ERR-CONTRIBUTION-NOT-FOUND))
        (contributor (get contributor contribution))
        (contributor-profile (unwrap! (map-get? user-profiles contributor) ERR-UNAUTHORIZED))
    )
        ;; Validations
        (asserts! (not (is-eq verifier contributor)) ERR-SELF-VERIFICATION)
        (asserts! (is-eq (get verification-status contribution) "pending") ERR-ALREADY-VERIFIED)
        (asserts! (and (>= rating u1) (<= rating MAX-RATING)) ERR-INVALID-RATING)
        
        ;; Update contribution with verification
        (map-set contributions contribution-id (merge contribution {
            verification-status: "verified",
            verifier: (some verifier),
            quality-rating: rating
        }))
        
        ;; Update contributor's average rating
        (let (
            (current-avg (get average-rating contributor-profile))
            (contributions-count (get contributions-count contributor-profile))
            (new-avg (/ (+ (* current-avg (- contributions-count u1)) rating) contributions-count))
        )
            (map-set user-profiles contributor (merge contributor-profile {
                average-rating: new-avg
            }))
        )
        
        ;; Award quality bonus if rating is high (4 or 5)
        (if (>= rating u4)
            (let (
                (quality-bonus (calculate-time-credits (get hours-contributed contribution) true false false))
                (original-credits (get time-credits-earned contribution))
                (bonus-credits (- quality-bonus original-credits))
            )
                (map-set user-profiles contributor (merge contributor-profile {
                    time-credits: (+ (get time-credits contributor-profile) bonus-credits)
                }))
            )
            true
        )
        
        (ok true)
    )
)

;; Request time credit transfer
(define-public (request-transfer (to principal) (amount uint) (purpose (string-ascii 100)))
    (let (
        (from tx-sender)
        (from-profile (unwrap! (map-get? user-profiles from) ERR-UNAUTHORIZED))
        (to-profile (unwrap! (map-get? user-profiles to) ERR-UNAUTHORIZED))
        (transfer-id (var-get next-transfer-id))
    )
        ;; Validations
        (asserts! (>= (get time-credits from-profile) amount) ERR-INSUFFICIENT-BALANCE)
        (asserts! (> amount u0) ERR-INVALID-HOURS)
        
        ;; Create transfer request
        (map-set transfer-requests transfer-id {
            from: from,
            to: to,
            amount: amount,
            purpose: purpose,
            status: "approved", ;; Auto-approve for now, can be changed to require approval
            created-block: stacks-block-height
        })
        
        ;; Execute transfer immediately (simplified version)
        (map-set user-profiles from (merge from-profile {
            time-credits: (- (get time-credits from-profile) amount),
            total-hours-received: (+ (get total-hours-received from-profile) amount)
        }))
        
        (map-set user-profiles to (merge to-profile {
            time-credits: (+ (get time-credits to-profile) amount),
            total-hours-received: (+ (get total-hours-received to-profile) amount)
        }))
        
        (var-set next-transfer-id (+ transfer-id u1))
        (ok transfer-id)
    )
)

;; Update user skill proficiency level
(define-public (update-skill-proficiency (skill (string-ascii 50)) (new-level uint))
    (let (
        (user tx-sender)
        (current-skill (default-to {
            proficiency-level: u1,
            hours-practiced: u0,
            certifications: u0,
            last-activity-block: u0
        } (map-get? user-skills { user: user, skill: skill })))
    )
        (asserts! (and (>= new-level u1) (<= new-level u5)) ERR-INVALID-RATING)
        (map-set user-skills { user: user, skill: skill } (merge current-skill {
            proficiency-level: new-level,
            last-activity-block: stacks-block-height
        }))
        (ok true)
    )
)

;; Emergency functions (only contract owner)

;; Emergency pause/unpause skill category
(define-public (toggle-skill-category (skill (string-ascii 50)))
    (let (
        (category-info (unwrap! (map-get? skill-categories skill) ERR-INVALID-SKILL))
    )
        (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-UNAUTHORIZED)
        (map-set skill-categories skill (merge category-info {
            is-active: (not (get is-active category-info))
        }))
        (ok true)
    )
)

;; title: time-contribution-tracker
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

