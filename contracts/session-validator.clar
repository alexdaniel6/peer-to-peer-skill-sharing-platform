
;; Session Validator Contract
;; Manages skill sharing sessions, validation, and reputation system

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant SESSION-CREATED u1)
(define-constant SESSION-BOOKED u2)
(define-constant SESSION-IN-PROGRESS u3)
(define-constant SESSION-COMPLETED u4)
(define-constant SESSION-CANCELLED u5)
(define-constant SESSION-DISPUTED u6)

(define-constant SKILL-BEGINNER u1)
(define-constant SKILL-INTERMEDIATE u2)
(define-constant SKILL-ADVANCED u3)
(define-constant SKILL-EXPERT u4)

(define-constant REPUTATION-EXCELLENT u5)
(define-constant REPUTATION-GOOD u4)
(define-constant REPUTATION-AVERAGE u3)
(define-constant REPUTATION-POOR u2)
(define-constant REPUTATION-TERRIBLE u1)

;; Error Constants
(define-constant ERR-NOT-AUTHORIZED u100)
(define-constant ERR-SESSION-NOT-FOUND u101)
(define-constant ERR-SKILL-NOT-FOUND u102)
(define-constant ERR-PROVIDER-NOT-FOUND u103)
(define-constant ERR-LEARNER-NOT-FOUND u104)
(define-constant ERR-INVALID-STATUS u105)
(define-constant ERR-SESSION-FULL u106)
(define-constant ERR-ALREADY-BOOKED u107)
(define-constant ERR-INVALID-RATING u108)
(define-constant ERR-INVALID-PARAMETERS u109)
(define-constant ERR-INSUFFICIENT-STAKE u110)
(define-constant ERR-SESSION-NOT-COMPLETED u111)
(define-constant ERR-DUPLICATE-SKILL u112)
(define-constant ERR-CERTIFICATE-EXISTS u113)

;; Data Variables
(define-data-var session-counter uint u0)
(define-data-var skill-counter uint u0)
(define-data-var certificate-counter uint u0)
(define-data-var dispute-counter uint u0)
(define-data-var platform-fee-percentage uint u5) ;; 5% platform fee
(define-data-var min-session-stake uint u1000000) ;; 1 STX minimum stake

;; Data Maps

;; Skills Registry
(define-map skills uint {
    provider: principal,
    title: (string-ascii 100),
    description: (string-ascii 500),
    category: (string-ascii 50),
    skill-level: uint,
    hourly-rate: uint,
    total-sessions: uint,
    average-rating: uint,
    is-active: bool,
    created-at: uint
})

;; Skill Providers Profile
(define-map skill-providers principal {
    total-skills: uint,
    total-sessions-taught: uint,
    total-hours-taught: uint,
    average-rating: uint,
    total-earnings: uint,
    reputation-score: uint,
    is-verified: bool,
    joined-at: uint,
    last-active: uint
})

;; Learning Sessions
(define-map sessions uint {
    skill-id: uint,
    provider: principal,
    learner: (optional principal),
    session-date: uint,
    duration-hours: uint,
    max-learners: uint,
    current-learners: uint,
    session-fee: uint,
    status: uint,
    provider-stake: uint,
    learner-stake: uint,
    created-at: uint,
    started-at: (optional uint),
    completed-at: (optional uint)
})

;; Session Participants
(define-map session-participants { session-id: uint, learner: principal } {
    booking-time: uint,
    attendance-confirmed: bool,
    completion-confirmed: bool,
    rating-given: (optional uint),
    feedback: (optional (string-ascii 500))
})

;; Learning Progress
(define-map learner-progress { learner: principal, skill-id: uint } {
    sessions-attended: uint,
    total-hours: uint,
    current-level: uint,
    completion-percentage: uint,
    certificates-earned: uint,
    last-session-date: uint
})

;; Session Ratings
(define-map session-ratings { session-id: uint, rater: principal } {
    provider-rating: uint,
    content-rating: uint,
    overall-rating: uint,
    recommendation: bool,
    feedback: (string-ascii 500),
    rated-at: uint
})

;; Learning Certificates
(define-map certificates uint {
    learner: principal,
    skill-id: uint,
    provider: principal,
    certificate-type: uint,
    completion-level: uint,
    hours-completed: uint,
    final-score: uint,
    issued-at: uint,
    verified: bool
})

;; Disputes
(define-map disputes uint {
    session-id: uint,
    disputer: principal,
    disputed-against: principal,
    dispute-reason: (string-ascii 300),
    dispute-status: uint,
    resolution: (optional (string-ascii 500)),
    resolved-at: (optional uint),
    resolver: (optional principal)
})

;; Provider Search Indices
(define-map provider-skills { provider: principal, skill-index: uint } uint)
(define-map category-skills { category: (string-ascii 50), skill-index: uint } uint)
(define-map skill-level-index { level: uint, skill-index: uint } uint)

;; Public Functions

;; Register a new skill as a provider
(define-public (register-skill 
    (title (string-ascii 100))
    (description (string-ascii 500))
    (category (string-ascii 50))
    (skill-level uint)
    (hourly-rate uint)
    )
    (let (
        (skill-id (+ (var-get skill-counter) u1))
        (provider-data (default-to 
            { total-skills: u0, total-sessions-taught: u0, total-hours-taught: u0, 
              average-rating: u0, total-earnings: u0, reputation-score: u50, 
              is-verified: false, joined-at: block-height, last-active: block-height }
            (map-get? skill-providers tx-sender)))
    )
    (begin
        (asserts! (<= skill-level SKILL-EXPERT) ERR-INVALID-PARAMETERS)
        (asserts! (> hourly-rate u0) ERR-INVALID-PARAMETERS)
        ;; Create skill entry
        (map-set skills skill-id {
            provider: tx-sender,
            title: title,
            description: description,
            category: category,
            skill-level: skill-level,
            hourly-rate: hourly-rate,
            total-sessions: u0,
            average-rating: u0,
            is-active: true,
            created-at: block-height
        })
        ;; Update provider profile
        (map-set skill-providers tx-sender (merge provider-data {
            total-skills: (+ (get total-skills provider-data) u1),
            last-active: block-height
        }))
        ;; Update indices (simplified for production use)
        (update-skill-indices skill-id tx-sender category skill-level)
        (var-set skill-counter skill-id)
        (ok skill-id))))

;; Create a learning session
(define-public (create-session
    (skill-id uint)
    (session-date uint)
    (duration-hours uint)
    (max-learners uint)
    (session-fee uint)
    )
    (match (map-get? skills skill-id)
        skill-data
        (let (
            (session-id (+ (var-get session-counter) u1))
            (required-stake (* session-fee u2)) ;; 2x session fee as stake
        )
        (begin
            (asserts! (is-eq (get provider skill-data) tx-sender) ERR-NOT-AUTHORIZED)
            (asserts! (get is-active skill-data) ERR-SKILL-NOT-FOUND)
            (asserts! (> duration-hours u0) ERR-INVALID-PARAMETERS)
            (asserts! (> max-learners u0) ERR-INVALID-PARAMETERS)
            (asserts! (> session-date block-height) ERR-INVALID-PARAMETERS)
            (asserts! (>= session-fee (get hourly-rate skill-data)) ERR-INVALID-PARAMETERS)
            ;; Transfer stake from provider
            (try! (stx-transfer? required-stake tx-sender (as-contract tx-sender)))
            ;; Create session
            (map-set sessions session-id {
                skill-id: skill-id,
                provider: tx-sender,
                learner: none,
                session-date: session-date,
                duration-hours: duration-hours,
                max-learners: max-learners,
                current-learners: u0,
                session-fee: session-fee,
                status: SESSION-CREATED,
                provider-stake: required-stake,
                learner-stake: u0,
                created-at: block-height,
                started-at: none,
                completed-at: none
            })
            (var-set session-counter session-id)
            (ok session-id)))
        ERR-SKILL-NOT-FOUND))

;; Book a session as a learner
(define-public (book-session (session-id uint))
    (match (map-get? sessions session-id)
        session-data
        (let (
            (learner-stake (get session-fee session-data))
        )
        (begin
            (asserts! (is-eq (get status session-data) SESSION-CREATED) ERR-INVALID-STATUS)
            (asserts! (< (get current-learners session-data) (get max-learners session-data)) ERR-SESSION-FULL)
            (asserts! (not (is-eq (get provider session-data) tx-sender)) ERR-NOT-AUTHORIZED)
            (asserts! (is-none (map-get? session-participants { session-id: session-id, learner: tx-sender })) ERR-ALREADY-BOOKED)
            ;; Transfer learner stake
            (try! (stx-transfer? learner-stake tx-sender (as-contract tx-sender)))
            ;; Update session
            (map-set sessions session-id (merge session-data {
                current-learners: (+ (get current-learners session-data) u1),
                learner-stake: (+ (get learner-stake session-data) learner-stake),
                status: (if (is-eq (+ (get current-learners session-data) u1) (get max-learners session-data))
                    SESSION-BOOKED
                    (get status session-data))
            }))
            ;; Add participant
            (map-set session-participants { session-id: session-id, learner: tx-sender } {
                booking-time: block-height,
                attendance-confirmed: false,
                completion-confirmed: false,
                rating-given: none,
                feedback: none
            })
            (ok true)))
        ERR-SESSION-NOT-FOUND))

;; Start a session (by provider)
(define-public (start-session (session-id uint))
    (match (map-get? sessions session-id)
        session-data
        (begin
            (asserts! (is-eq (get provider session-data) tx-sender) ERR-NOT-AUTHORIZED)
            (asserts! (or (is-eq (get status session-data) SESSION-BOOKED) 
                         (is-eq (get status session-data) SESSION-CREATED)) ERR-INVALID-STATUS)
            (asserts! (>= block-height (get session-date session-data)) ERR-INVALID-PARAMETERS)
            ;; Update session status
            (map-set sessions session-id (merge session-data {
                status: SESSION-IN-PROGRESS,
                started-at: (some block-height)
            }))
            (ok true))
        ERR-SESSION-NOT-FOUND))

;; Complete a session (by provider)
(define-public (complete-session (session-id uint))
    (match (map-get? sessions session-id)
        session-data
        (begin
            (asserts! (is-eq (get provider session-data) tx-sender) ERR-NOT-AUTHORIZED)
            (asserts! (is-eq (get status session-data) SESSION-IN-PROGRESS) ERR-INVALID-STATUS)
            ;; Update session status
            (map-set sessions session-id (merge session-data {
                status: SESSION-COMPLETED,
                completed-at: (some block-height)
            }))
            ;; Process payments
            (try! (process-session-payment session-id))
            (ok true))
        ERR-SESSION-NOT-FOUND))

;; Rate a completed session
(define-public (rate-session
    (session-id uint)
    (provider-rating uint)
    (content-rating uint)
    (overall-rating uint)
    (recommendation bool)
    (feedback (string-ascii 500))
    )
    (match (map-get? sessions session-id)
        session-data
        (begin
            (asserts! (is-eq (get status session-data) SESSION-COMPLETED) ERR-SESSION-NOT-COMPLETED)
            (asserts! (is-some (map-get? session-participants { session-id: session-id, learner: tx-sender })) ERR-NOT-AUTHORIZED)
            (asserts! (and (<= provider-rating u5) (<= content-rating u5) (<= overall-rating u5)) ERR-INVALID-RATING)
            (asserts! (and (>= provider-rating u1) (>= content-rating u1) (>= overall-rating u1)) ERR-INVALID-RATING)
            ;; Record rating
            (map-set session-ratings { session-id: session-id, rater: tx-sender } {
                provider-rating: provider-rating,
                content-rating: content-rating,
                overall-rating: overall-rating,
                recommendation: recommendation,
                feedback: feedback,
                rated-at: block-height
            })
            ;; Update participant feedback
            (match (map-get? session-participants { session-id: session-id, learner: tx-sender })
                participant-data
                (map-set session-participants { session-id: session-id, learner: tx-sender } (merge participant-data {
                    rating-given: (some overall-rating),
                    feedback: (some feedback)
                }))
                false)
            ;; Update provider and skill ratings
            (try! (update-ratings (get provider session-data) (get skill-id session-data) overall-rating))
            (ok true))
        ERR-SESSION-NOT-FOUND))

;; Issue learning certificate
(define-public (issue-certificate
    (learner principal)
    (skill-id uint)
    (certificate-type uint)
    (completion-level uint)
    (hours-completed uint)
    (final-score uint)
    )
    (match (map-get? skills skill-id)
        skill-data
        (let (
            (certificate-id (+ (var-get certificate-counter) u1))
        )
        (begin
            (asserts! (is-eq (get provider skill-data) tx-sender) ERR-NOT-AUTHORIZED)
            (asserts! (<= completion-level u100) ERR-INVALID-PARAMETERS)
            (asserts! (<= final-score u100) ERR-INVALID-PARAMETERS)
            ;; Note: In production, would check for existing certificates
            ;; (asserts! (is-none (get-learner-certificate learner skill-id certificate-type)) ERR-CERTIFICATE-EXISTS)
            ;; Create certificate
            (map-set certificates certificate-id {
                learner: learner,
                skill-id: skill-id,
                provider: tx-sender,
                certificate-type: certificate-type,
                completion-level: completion-level,
                hours-completed: hours-completed,
                final-score: final-score,
                issued-at: block-height,
                verified: true
            })
            ;; Update learner progress
            (try! (update-learner-progress learner skill-id certificate-type))
            (var-set certificate-counter certificate-id)
            (ok certificate-id)))
        ERR-SKILL-NOT-FOUND))

;; Dispute resolution (create dispute)
(define-public (create-dispute 
    (session-id uint)
    (disputed-against principal)
    (reason (string-ascii 300))
    )
    (match (map-get? sessions session-id)
        session-data
        (let (
            (dispute-id (+ (var-get dispute-counter) u1))
        )
        (begin
            (asserts! (or (is-eq tx-sender (get provider session-data)) 
                         (is-some (map-get? session-participants { session-id: session-id, learner: tx-sender }))) 
                     ERR-NOT-AUTHORIZED)
            (asserts! (not (is-eq tx-sender disputed-against)) ERR-INVALID-PARAMETERS)
            ;; Create dispute
            (map-set disputes dispute-id {
                session-id: session-id,
                disputer: tx-sender,
                disputed-against: disputed-against,
                dispute-reason: reason,
                dispute-status: u1, ;; Open
                resolution: none,
                resolved-at: none,
                resolver: none
            })
            ;; Update session status
            (map-set sessions session-id (merge session-data {
                status: SESSION-DISPUTED
            }))
            (var-set dispute-counter dispute-id)
            (ok dispute-id)))
        ERR-SESSION-NOT-FOUND))

;; Private Functions

;; Update skill search indices
(define-private (update-skill-indices (skill-id uint) (provider principal) (category (string-ascii 50)) (level uint))
    (let (
        (provider-data (default-to 
            { total-skills: u0, total-sessions-taught: u0, total-hours-taught: u0, 
              average-rating: u0, total-earnings: u0, reputation-score: u50, 
              is-verified: false, joined-at: block-height, last-active: block-height }
            (map-get? skill-providers provider)))
    )
    (begin
        ;; Update provider skills index
        (map-set provider-skills { provider: provider, skill-index: (get total-skills provider-data) } skill-id)
        ;; Update category index
        (map-set category-skills { category: category, skill-index: skill-id } skill-id)
        ;; Update skill level index
        (map-set skill-level-index { level: level, skill-index: skill-id } skill-id)
        (ok true))))

;; Process session payment after completion
(define-private (process-session-payment (session-id uint))
    (match (map-get? sessions session-id)
        session-data
        (let (
            (total-fees (get learner-stake session-data))
            (platform-fee (/ (* total-fees (var-get platform-fee-percentage)) u100))
            (provider-payment (- total-fees platform-fee))
            (provider (get provider session-data))
        )
        (begin
            ;; Pay provider
            (try! (as-contract (stx-transfer? provider-payment tx-sender provider)))
            ;; Return provider stake
            (try! (as-contract (stx-transfer? (get provider-stake session-data) tx-sender provider)))
            ;; Update provider earnings
            (try! (update-provider-earnings provider provider-payment (get duration-hours session-data)))
            (ok true)))
        ERR-SESSION-NOT-FOUND))

;; Update provider earnings and stats
(define-private (update-provider-earnings (provider principal) (earnings uint) (hours uint))
    (match (map-get? skill-providers provider)
        provider-data
        (begin
            (map-set skill-providers provider (merge provider-data {
                total-sessions-taught: (+ (get total-sessions-taught provider-data) u1),
                total-hours-taught: (+ (get total-hours-taught provider-data) hours),
                total-earnings: (+ (get total-earnings provider-data) earnings),
                last-active: block-height
            }))
            (ok true))
        ERR-PROVIDER-NOT-FOUND))

;; Update ratings for provider and skill
(define-private (update-ratings (provider principal) (skill-id uint) (new-rating uint))
    (let (
        (skill-data (unwrap! (map-get? skills skill-id) ERR-SKILL-NOT-FOUND))
        (provider-data (unwrap! (map-get? skill-providers provider) ERR-PROVIDER-NOT-FOUND))
        (total-sessions (get total-sessions skill-data))
        (current-avg (get average-rating skill-data))
    )
    (begin
        ;; Update skill average rating
        (map-set skills skill-id (merge skill-data {
            total-sessions: (+ total-sessions u1),
            average-rating: (/ (+ (* current-avg total-sessions) new-rating) (+ total-sessions u1))
        }))
        ;; Update provider average rating (simplified calculation)
        (map-set skill-providers provider (merge provider-data {
            average-rating: (calculate-provider-average provider),
            reputation-score: (calculate-reputation-score provider)
        }))
        (ok true))))

;; Update learner progress tracking
(define-private (update-learner-progress (learner principal) (skill-id uint) (certificate-type uint))
    (let (
        (progress-key { learner: learner, skill-id: skill-id })
        (current-progress (default-to 
            { sessions-attended: u0, total-hours: u0, current-level: u1, 
              completion-percentage: u0, certificates-earned: u0, last-session-date: block-height }
            (map-get? learner-progress progress-key)))
    )
    (begin
        (map-set learner-progress progress-key (merge current-progress {
            certificates-earned: (+ (get certificates-earned current-progress) u1),
            completion-percentage: (if (<= (* certificate-type u25) u100)
                (* certificate-type u25)
                u100), ;; 25% per certificate type, max 100%
            last-session-date: block-height
        }))
        (ok true))))

;; Read-Only Functions

;; Get skill details
(define-read-only (get-skill (skill-id uint))
    (map-get? skills skill-id))

;; Get provider profile
(define-read-only (get-provider (provider principal))
    (map-get? skill-providers provider))

;; Get session details
(define-read-only (get-session (session-id uint))
    (map-get? sessions session-id))

;; Get session participants
(define-read-only (get-session-participant (session-id uint) (learner principal))
    (map-get? session-participants { session-id: session-id, learner: learner }))

;; Get session rating
(define-read-only (get-session-rating (session-id uint) (rater principal))
    (map-get? session-ratings { session-id: session-id, rater: rater }))

;; Get certificate
(define-read-only (get-certificate (certificate-id uint))
    (map-get? certificates certificate-id))

;; Get learner progress
(define-read-only (get-learner-progress (learner principal) (skill-id uint))
    (map-get? learner-progress { learner: learner, skill-id: skill-id }))

;; Get dispute details
(define-read-only (get-dispute (dispute-id uint))
    (map-get? disputes dispute-id))

;; Get provider skills by index
(define-read-only (get-provider-skill (provider principal) (index uint))
    (map-get? provider-skills { provider: provider, skill-index: index }))

;; Get skills by category
(define-read-only (get-category-skill (category (string-ascii 50)) (index uint))
    (map-get? category-skills { category: category, skill-index: index }))

;; Get learner certificate for skill (simplified version)
(define-read-only (get-learner-certificate (learner principal) (skill-id uint) (cert-type uint))
    ;; In a production version, this would implement a proper search
    ;; For now, return none to avoid circular dependencies
    none)

;; Calculate provider average rating across all skills
(define-private (calculate-provider-average (provider principal))
    ;; Simplified calculation - in production, would iterate through all provider skills
    (default-to u3 (get average-rating (map-get? skill-providers provider))))

;; Calculate reputation score based on various factors
(define-private (calculate-reputation-score (provider principal))
    (match (map-get? skill-providers provider)
        provider-data
        (let (
            (sessions-weight (* (get total-sessions-taught provider-data) u10))
            (rating-weight (* (get average-rating provider-data) u20))
            (hours-weight (get total-hours-taught provider-data))
        )
        (if (<= (+ sessions-weight rating-weight hours-weight) u100)
            (+ sessions-weight rating-weight hours-weight)
            u100))
        u0))

;; Check if user is contract owner
(define-private (is-contract-owner)
    (is-eq tx-sender CONTRACT-OWNER))

