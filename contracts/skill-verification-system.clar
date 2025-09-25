;; Universal Time Exchange - Skill Verification System Contract
;; Peer review and certification of service quality and expertise levels

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-UNAUTHORIZED (err u200))
(define-constant ERR-INVALID-RATING (err u201))
(define-constant ERR-SKILL-NOT-FOUND (err u202))
(define-constant ERR-REVIEW-NOT-FOUND (err u203))
(define-constant ERR-ALREADY-REVIEWED (err u204))
(define-constant ERR-SELF-REVIEW (err u205))
(define-constant ERR-INSUFFICIENT-REPUTATION (err u206))
(define-constant MAX-RATING u5)
(define-constant MIN-RATING u1)
(define-constant MIN-REPUTATION-TO-REVIEW u10)
(define-constant CERTIFICATION-VALIDITY-BLOCKS u144000) ;; ~1 year in blocks

;; Data Variables
(define-data-var next-review-id uint u1)
(define-data-var next-certification-id uint u1)
(define-data-var next-endorsement-id uint u1)
(define-data-var total-reviews uint u0)
(define-data-var total-certifications uint u0)

;; Data Maps

;; Skill definitions and metadata
(define-map skills (string-ascii 50) {
    category: (string-ascii 30),
    description: (string-ascii 200),
    difficulty-level: uint, ;; 1-5 scale
    required-hours: uint,
    is-active: bool,
    created-block: uint,
    total-practitioners: uint
})

;; Individual skill reviews
(define-map skill-reviews uint {
    reviewer: principal,
    reviewee: principal,
    skill: (string-ascii 50),
    quality-rating: uint, ;; 1-5 scale
    professionalism-rating: uint, ;; 1-5 scale
    reliability-rating: uint, ;; 1-5 scale
    overall-rating: uint,
    review-text: (string-ascii 300),
    review-block: uint,
    is-verified: bool
})

;; User reputation scores
(define-map user-reputation principal {
    total-reviews-given: uint,
    total-reviews-received: uint,
    average-rating-received: uint,
    reputation-score: uint,
    reviewer-level: uint, ;; 1-5 scale
    is-trusted-reviewer: bool,
    last-activity-block: uint
})

;; Skill certifications
(define-map certifications uint {
    holder: principal,
    skill: (string-ascii 50),
    level: uint, ;; 1-5 scale (Novice to Expert)
    issued-by: principal,
    issued-block: uint,
    expires-block: uint,
    is-active: bool
})

;; Skill endorsements
(define-map endorsements uint {
    endorser: principal,
    endorsee: principal,
    skill: (string-ascii 50),
    endorsement-type: (string-ascii 20),
    endorsement-block: uint,
    weight: uint
})

;; User skill mastery tracking
(define-map skill-mastery { user: principal, skill: (string-ascii 50) } {
    current-level: uint,
    hours-practiced: uint,
    successful-projects: uint,
    peer-confirmations: uint,
    last-assessment-block: uint,
    mastery-score: uint
})

;; Read-only functions

;; Get skill information
(define-read-only (get-skill (skill-name (string-ascii 50)))
    (map-get? skills skill-name)
)

;; Get skill review details
(define-read-only (get-skill-review (review-id uint))
    (map-get? skill-reviews review-id)
)

;; Get user reputation
(define-read-only (get-user-reputation (user principal))
    (default-to {
        total-reviews-given: u0,
        total-reviews-received: u0,
        average-rating-received: u0,
        reputation-score: u0,
        reviewer-level: u1,
        is-trusted-reviewer: false,
        last-activity-block: u0
    } (map-get? user-reputation user))
)

;; Get certification details
(define-read-only (get-certification (cert-id uint))
    (map-get? certifications cert-id)
)

;; Get endorsement details
(define-read-only (get-endorsement (endorsement-id uint))
    (map-get? endorsements endorsement-id)
)

;; Get skill mastery for user
(define-read-only (get-skill-mastery (user principal) (skill (string-ascii 50)))
    (map-get? skill-mastery { user: user, skill: skill })
)

;; Calculate overall skill rating for user
(define-read-only (calculate-skill-rating (user principal) (skill (string-ascii 50)))
    (let (
        (mastery-data (get-skill-mastery user skill))
        (reputation-data (get-user-reputation user))
    )
        (match mastery-data mastery
            {
                base-score: (get mastery-score mastery),
                reputation-bonus: (/ (get reputation-score reputation-data) u10),
                final-score: (+ (get mastery-score mastery) (/ (get reputation-score reputation-data) u10))
            }
            { base-score: u0, reputation-bonus: u0, final-score: u0 }
        )
    )
)

;; Get system statistics
(define-read-only (get-verification-stats)
    {
        total-reviews: (var-get total-reviews),
        total-certifications: (var-get total-certifications),
        next-review-id: (var-get next-review-id)
    }
)

;; Public functions

;; Register a new skill in the system
(define-public (register-skill 
    (skill-name (string-ascii 50))
    (category (string-ascii 30))
    (description (string-ascii 200))
    (difficulty uint)
    (required-hours uint)
)
    (begin
        (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-UNAUTHORIZED)
        (asserts! (and (>= difficulty u1) (<= difficulty u5)) ERR-INVALID-RATING)
        (asserts! (> required-hours u0) ERR-INVALID-RATING)
        
        (map-set skills skill-name {
            category: category,
            description: description,
            difficulty-level: difficulty,
            required-hours: required-hours,
            is-active: true,
            created-block: stacks-block-height,
            total-practitioners: u0
        })
        (ok true)
    )
)

;; Submit a skill review
(define-public (submit-skill-review
    (reviewee principal)
    (skill (string-ascii 50))
    (quality-rating uint)
    (professionalism-rating uint)
    (reliability-rating uint)
    (review-text (string-ascii 300))
)
    (let (
        (reviewer tx-sender)
        (review-id (var-get next-review-id))
        (reviewer-rep (get-user-reputation reviewer))
        (reviewee-rep (get-user-reputation reviewee))
        (skill-info (unwrap! (map-get? skills skill) ERR-SKILL-NOT-FOUND))
        (overall-rating (/ (+ quality-rating professionalism-rating reliability-rating) u3))
    )
        ;; Validations
        (asserts! (not (is-eq reviewer reviewee)) ERR-SELF-REVIEW)
        (asserts! (and (>= quality-rating MIN-RATING) (<= quality-rating MAX-RATING)) ERR-INVALID-RATING)
        (asserts! (and (>= professionalism-rating MIN-RATING) (<= professionalism-rating MAX-RATING)) ERR-INVALID-RATING)
        (asserts! (and (>= reliability-rating MIN-RATING) (<= reliability-rating MAX-RATING)) ERR-INVALID-RATING)
        (asserts! (>= (get reputation-score reviewer-rep) MIN-REPUTATION-TO-REVIEW) ERR-INSUFFICIENT-REPUTATION)
        
        ;; Create the review
        (map-set skill-reviews review-id {
            reviewer: reviewer,
            reviewee: reviewee,
            skill: skill,
            quality-rating: quality-rating,
            professionalism-rating: professionalism-rating,
            reliability-rating: reliability-rating,
            overall-rating: overall-rating,
            review-text: review-text,
            review-block: stacks-block-height,
            is-verified: false
        })
        
        ;; Update reviewer reputation
        (map-set user-reputation reviewer (merge reviewer-rep {
            total-reviews-given: (+ (get total-reviews-given reviewer-rep) u1),
            last-activity-block: stacks-block-height
        }))
        
        ;; Update reviewee reputation
        (let (
            (new-review-count (+ (get total-reviews-received reviewee-rep) u1))
            (current-avg (get average-rating-received reviewee-rep))
            (new-avg (/ (+ (* current-avg (- new-review-count u1)) overall-rating) new-review-count))
        )
            (map-set user-reputation reviewee (merge reviewee-rep {
                total-reviews-received: new-review-count,
                average-rating-received: new-avg,
                reputation-score: (+ (get reputation-score reviewee-rep) (/ overall-rating u2)),
                last-activity-block: stacks-block-height
            }))
        )
        
        ;; Update skill mastery for reviewee
        (let (
            (current-mastery (default-to {
                current-level: u1,
                hours-practiced: u0,
                successful-projects: u0,
                peer-confirmations: u0,
                last-assessment-block: u0,
                mastery-score: u0
            } (map-get? skill-mastery { user: reviewee, skill: skill })))
        )
            (map-set skill-mastery { user: reviewee, skill: skill } (merge current-mastery {
                peer-confirmations: (+ (get peer-confirmations current-mastery) u1),
                mastery-score: (+ (get mastery-score current-mastery) overall-rating),
                last-assessment-block: stacks-block-height
            }))
        )
        
        ;; Update global stats
        (var-set total-reviews (+ (var-get total-reviews) u1))
        (var-set next-review-id (+ review-id u1))
        
        (ok review-id)
    )
)

;; Issue a skill certification
(define-public (issue-certification
    (holder principal)
    (skill (string-ascii 50))
    (level uint)
)
    (let (
        (issuer tx-sender)
        (cert-id (var-get next-certification-id))
        (issuer-rep (get-user-reputation issuer))
        (skill-info (unwrap! (map-get? skills skill) ERR-SKILL-NOT-FOUND))
        (holder-mastery (get-skill-mastery holder skill))
    )
        ;; Validations
        (asserts! (and (>= level u1) (<= level u5)) ERR-INVALID-RATING)
        (asserts! (>= (get reputation-score issuer-rep) u50) ERR-INSUFFICIENT-REPUTATION)
        (asserts! (get is-trusted-reviewer issuer-rep) ERR-UNAUTHORIZED)
        
        ;; Create certification
        (map-set certifications cert-id {
            holder: holder,
            skill: skill,
            level: level,
            issued-by: issuer,
            issued-block: stacks-block-height,
            expires-block: (+ stacks-block-height CERTIFICATION-VALIDITY-BLOCKS),
            is-active: true
        })
        
        ;; Update skill mastery
        (match holder-mastery mastery
            (map-set skill-mastery { user: holder, skill: skill } (merge mastery {
                current-level: (if (> level (get current-level mastery)) level (get current-level mastery)),
                mastery-score: (+ (get mastery-score mastery) (* level u10)),
                last-assessment-block: stacks-block-height
            }))
            (map-set skill-mastery { user: holder, skill: skill } {
                current-level: level,
                hours-practiced: u0,
                successful-projects: u0,
                peer-confirmations: u0,
                last-assessment-block: stacks-block-height,
                mastery-score: (* level u10)
            })
        )
        
        ;; Update global stats
        (var-set total-certifications (+ (var-get total-certifications) u1))
        (var-set next-certification-id (+ cert-id u1))
        
        (ok cert-id)
    )
)

;; Endorse someone's skill
(define-public (endorse-skill
    (endorsee principal)
    (skill (string-ascii 50))
    (endorsement-type (string-ascii 20))
)
    (let (
        (endorser tx-sender)
        (endorsement-id (var-get next-endorsement-id))
        (endorser-rep (get-user-reputation endorser))
    )
        ;; Validations
        (asserts! (not (is-eq endorser endorsee)) ERR-SELF-REVIEW)
        (asserts! (is-some (map-get? skills skill)) ERR-SKILL-NOT-FOUND)
        (asserts! (> (get reputation-score endorser-rep) u5) ERR-INSUFFICIENT-REPUTATION)
        
        ;; Create endorsement with weight calculation
        (let (
            (weight (if (< (/ (get reputation-score endorser-rep) u10) u10) 
                        (/ (get reputation-score endorser-rep) u10) 
                        u10))
        )
            (map-set endorsements endorsement-id {
                endorser: endorser,
                endorsee: endorsee,
                skill: skill,
                endorsement-type: endorsement-type,
                endorsement-block: stacks-block-height,
                weight: weight
            })
        )
        
        ;; Update endorsee's mastery score
        (let (
            (current-mastery (default-to {
                current-level: u1,
                hours-practiced: u0,
                successful-projects: u0,
                peer-confirmations: u0,
                last-assessment-block: u0,
                mastery-score: u0
            } (map-get? skill-mastery { user: endorsee, skill: skill })))
        )
            (map-set skill-mastery { user: endorsee, skill: skill } (merge current-mastery {
                mastery-score: (+ (get mastery-score current-mastery) u2),
                last-assessment-block: stacks-block-height
            }))
        )
        
        (var-set next-endorsement-id (+ endorsement-id u1))
        (ok endorsement-id)
    )
)

;; Report skill hours practiced
(define-public (report-skill-practice (skill (string-ascii 50)) (hours uint))
    (let (
        (practitioner tx-sender)
        (current-mastery (default-to {
            current-level: u1,
            hours-practiced: u0,
            successful-projects: u0,
            peer-confirmations: u0,
            last-assessment-block: u0,
            mastery-score: u0
        } (map-get? skill-mastery { user: practitioner, skill: skill })))
    )
        ;; Validations
        (asserts! (is-some (map-get? skills skill)) ERR-SKILL-NOT-FOUND)
        (asserts! (> hours u0) ERR-INVALID-RATING)
        
        ;; Update skill mastery
        (map-set skill-mastery { user: practitioner, skill: skill } (merge current-mastery {
            hours-practiced: (+ (get hours-practiced current-mastery) hours),
            successful-projects: (+ (get successful-projects current-mastery) u1),
            mastery-score: (+ (get mastery-score current-mastery) (/ hours u10)),
            last-assessment-block: stacks-block-height
        }))
        
        (ok true)
    )
)

;; Admin functions

;; Promote user to trusted reviewer
(define-public (promote-to-trusted-reviewer (user principal))
    (let (
        (user-rep (get-user-reputation user))
    )
        (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-UNAUTHORIZED)
        (asserts! (>= (get reputation-score user-rep) u100) ERR-INSUFFICIENT-REPUTATION)
        (asserts! (>= (get total-reviews-given user-rep) u10) ERR-INSUFFICIENT-REPUTATION)
        
        (map-set user-reputation user (merge user-rep {
            is-trusted-reviewer: true,
            reviewer-level: u5
        }))
        (ok true)
    )
)

;; Toggle skill active status
(define-public (toggle-skill-status (skill (string-ascii 50)))
    (let (
        (skill-info (unwrap! (map-get? skills skill) ERR-SKILL-NOT-FOUND))
    )
        (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-UNAUTHORIZED)
        (map-set skills skill (merge skill-info {
            is-active: (not (get is-active skill-info))
        }))
        (ok true)
    )
)

;; title: skill-verification-system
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

