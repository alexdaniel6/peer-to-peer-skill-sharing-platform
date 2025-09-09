
;; Skill Credits Token Contract
;; SIP-010 Fungible Token for Skill Sharing Platform

(impl-trait 'SP3FBR2AGK5H9QBDH3EEN6DF8EK8JY7RX8QJ5SVTE.sip-010-trait-ft-standard.sip-010-trait)

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant TOKEN-NAME "Skill Credits")
(define-constant TOKEN-SYMBOL "SKILL")
(define-constant TOKEN-DECIMALS u6)
(define-constant TOKEN-URI u"https://skillshare.stacks.dev/token")

;; Token supply and distribution
(define-constant MAX-SUPPLY u1000000000000000) ;; 1 billion tokens with 6 decimals
(define-constant INITIAL-SUPPLY u100000000000000) ;; 100 million initial supply
(define-constant TEACHING-REWARD u1000000) ;; 1 SKILL per session
(define-constant LEARNING-REWARD u500000) ;; 0.5 SKILL per session completed
(define-constant RATING-BONUS u250000) ;; 0.25 SKILL for 5-star ratings
(define-constant REFERRAL-REWARD u2000000) ;; 2 SKILL for referrals
(define-constant GOVERNANCE-REWARD u100000) ;; 0.1 SKILL for governance participation

;; Staking and reward constants
(define-constant MIN-STAKE-AMOUNT u5000000) ;; 5 SKILL minimum stake
(define-constant STAKE-LOCK-PERIOD u144) ;; 144 blocks (~24 hours)
(define-constant BASE-APY u10) ;; 10% base APY for staking
(define-constant MAX-MULTIPLIER u200) ;; 2x maximum multiplier

;; Error constants
(define-constant ERR-NOT-AUTHORIZED u1000)
(define-constant ERR-INSUFFICIENT-BALANCE u1001)
(define-constant ERR-INSUFFICIENT-ALLOWANCE u1002)
(define-constant ERR-INVALID-RECIPIENT u1003)
(define-constant ERR-INVALID-AMOUNT u1004)
(define-constant ERR-STAKE-LOCKED u1005)
(define-constant ERR-INSUFFICIENT-STAKE u1006)
(define-constant ERR-INVALID-PARAMETERS u1007)
(define-constant ERR-MAX-SUPPLY-REACHED u1008)
(define-constant ERR-TRANSFER-FAILED u1009)
(define-constant ERR-MINT-FAILED u1010)
(define-constant ERR-BURN-FAILED u1011)

;; Data Variables
(define-data-var total-supply uint INITIAL-SUPPLY)
(define-data-var contract-owner principal CONTRACT-OWNER)
(define-data-var governance-token-required uint u10000000) ;; 10 SKILL for governance
(define-data-var platform-fee-collector principal CONTRACT-OWNER)
(define-data-var rewards-pool uint u0)
(define-data-var total-staked uint u0)
(define-data-var reward-rate-per-block uint u100) ;; Rewards per block
(define-data-var last-reward-block uint block-height)

;; Data Maps

;; Core SIP-010 maps
(define-map token-balances principal uint)
(define-map token-allowances { owner: principal, spender: principal } uint)

;; Staking system maps
(define-map user-stakes principal {
    amount: uint,
    stake-block: uint,
    lock-blocks: uint,
    last-reward-claim: uint,
    multiplier: uint,
    total-rewards-claimed: uint
})

(define-map stake-rewards principal {
    pending-rewards: uint,
    lifetime-rewards: uint,
    last-calculation-block: uint
})

;; Learning and teaching rewards
(define-map user-activity principal {
    sessions-taught: uint,
    sessions-learned: uint,
    total-teaching-rewards: uint,
    total-learning-rewards: uint,
    rating-bonus-rewards: uint,
    referral-rewards: uint,
    governance-rewards: uint,
    last-activity-block: uint
})

;; Referral system
(define-map user-referrals principal {
    referrer: (optional principal),
    referrals-count: uint,
    total-referral-rewards: uint
})

;; Governance participation
(define-map governance-participation principal {
    proposals-voted: uint,
    proposals-created: uint,
    voting-power: uint,
    last-participation-block: uint
})

;; Platform metrics
(define-map platform-stats (string-ascii 20) uint)

;; Initialize contract
(begin
    ;; Set initial balance for contract owner
    (map-set token-balances CONTRACT-OWNER INITIAL-SUPPLY)
    ;; Initialize platform stats
    (map-set platform-stats "total-users" u0)
    (map-set platform-stats "total-sessions" u0)
    (map-set platform-stats "total-rewards-paid" u0))

;; SIP-010 Implementation

;; Get token name
(define-read-only (get-name)
    (ok TOKEN-NAME))

;; Get token symbol
(define-read-only (get-symbol)
    (ok TOKEN-SYMBOL))

;; Get token decimals
(define-read-only (get-decimals)
    (ok TOKEN-DECIMALS))

;; Get total supply
(define-read-only (get-total-supply)
    (ok (var-get total-supply)))

;; Get token URI
(define-read-only (get-token-uri)
    (ok (some TOKEN-URI)))

;; Get balance of user
(define-read-only (get-balance (user principal))
    (ok (default-to u0 (map-get? token-balances user))))

;; Set balance helper
(define-private (set-balance (user principal) (balance uint))
    (map-set token-balances user balance))

;; Transfer tokens
(define-public (transfer (amount uint) (recipient principal) (memo (optional (buff 34))))
    (let (
        (sender-balance (default-to u0 (map-get? token-balances tx-sender)))
        (recipient-balance (default-to u0 (map-get? token-balances recipient)))
    )
    (begin
        (asserts! (> amount u0) ERR-INVALID-AMOUNT)
        (asserts! (not (is-eq tx-sender recipient)) ERR-INVALID-RECIPIENT)
        (asserts! (>= sender-balance amount) ERR-INSUFFICIENT-BALANCE)
        ;; Update balances
        (set-balance tx-sender (- sender-balance amount))
        (set-balance recipient (+ recipient-balance amount))
        ;; Print transfer event
        (print {
            type: "transfer",
            sender: tx-sender,
            recipient: recipient,
            amount: amount,
            memo: memo
        })
        (ok true))))

;; Get allowance
(define-read-only (get-allowance (owner principal) (spender principal))
    (ok (default-to u0 (map-get? token-allowances { owner: owner, spender: spender }))))

;; Approve spender
(define-public (approve (spender principal) (amount uint))
    (begin
        (asserts! (not (is-eq tx-sender spender)) ERR-INVALID-RECIPIENT)
        (map-set token-allowances { owner: tx-sender, spender: spender } amount)
        (print {
            type: "approval",
            owner: tx-sender,
            spender: spender,
            amount: amount
        })
        (ok true)))

;; Transfer from (using allowance)
(define-public (transfer-from (owner principal) (recipient principal) (amount uint))
    (let (
        (owner-balance (unwrap! (get-balance owner) ERR-INSUFFICIENT-BALANCE))
        (recipient-balance (unwrap! (get-balance recipient) ERR-INVALID-RECIPIENT))
        (current-allowance (unwrap! (get-allowance owner tx-sender) ERR-INSUFFICIENT-ALLOWANCE))
    )
    (begin
        (asserts! (> amount u0) ERR-INVALID-AMOUNT)
        (asserts! (not (is-eq owner recipient)) ERR-INVALID-RECIPIENT)
        (asserts! (>= owner-balance amount) ERR-INSUFFICIENT-BALANCE)
        (asserts! (>= current-allowance amount) ERR-INSUFFICIENT-ALLOWANCE)
        ;; Update balances and allowance
        (set-balance owner (- owner-balance amount))
        (set-balance recipient (+ recipient-balance amount))
        (map-set token-allowances { owner: owner, spender: tx-sender } (- current-allowance amount))
        ;; Print transfer event
        (print {
            type: "transfer-from",
            owner: owner,
            spender: tx-sender,
            recipient: recipient,
            amount: amount
        })
        (ok true))))

;; Platform-specific Functions

;; Stake tokens for rewards
(define-public (stake-tokens (amount uint) (lock-blocks uint))
    (let (
        (user-balance (unwrap! (get-balance tx-sender) ERR-INSUFFICIENT-BALANCE))
        (current-stake (default-to 
            { amount: u0, stake-block: u0, lock-blocks: u0, last-reward-claim: block-height, 
              multiplier: u100, total-rewards-claimed: u0 }
            (map-get? user-stakes tx-sender)))
    )
    (begin
        (asserts! (>= amount MIN-STAKE-AMOUNT) ERR-INSUFFICIENT-STAKE)
        (asserts! (>= user-balance amount) ERR-INSUFFICIENT-BALANCE)
        (asserts! (>= lock-blocks STAKE-LOCK-PERIOD) ERR-INVALID-PARAMETERS)
        ;; Claim pending rewards first (if user has existing stakes)
        (if (> (get amount current-stake) u0)
            (begin 
                (try! (claim-staking-rewards))
                true)
            true)
        ;; Transfer tokens to contract
        (set-balance tx-sender (- user-balance amount))
        ;; Update stake information
        (map-set user-stakes tx-sender {
            amount: (+ (get amount current-stake) amount),
            stake-block: block-height,
            lock-blocks: lock-blocks,
            last-reward-claim: block-height,
            multiplier: (calculate-stake-multiplier lock-blocks),
            total-rewards-claimed: (get total-rewards-claimed current-stake)
        })
        ;; Update global staked amount
        (var-set total-staked (+ (var-get total-staked) amount))
        ;; Initialize reward tracking
        (map-set stake-rewards tx-sender {
            pending-rewards: u0,
            lifetime-rewards: (default-to u0 (get lifetime-rewards (map-get? stake-rewards tx-sender))),
            last-calculation-block: block-height
        })
        (print {
            type: "stake",
            user: tx-sender,
            amount: amount,
            lock-blocks: lock-blocks,
            total-staked: (get amount current-stake)
        })
        (ok true))))

;; Unstake tokens
(define-public (unstake-tokens (amount uint))
    (match (map-get? user-stakes tx-sender)
        stake-data
        (let (
            (user-balance (unwrap! (get-balance tx-sender) ERR-INSUFFICIENT-BALANCE))
            (stake-end-block (+ (get stake-block stake-data) (get lock-blocks stake-data)))
        )
        (begin
            (asserts! (>= block-height stake-end-block) ERR-STAKE-LOCKED)
            (asserts! (>= (get amount stake-data) amount) ERR-INSUFFICIENT-STAKE)
            ;; Claim pending rewards
            (try! (claim-staking-rewards))
            ;; Update stake amount
            (if (is-eq (get amount stake-data) amount)
                ;; Remove stake completely
                (map-delete user-stakes tx-sender)
                ;; Reduce stake amount
                (map-set user-stakes tx-sender (merge stake-data {
                    amount: (- (get amount stake-data) amount)
                })))
            ;; Return tokens to user
            (set-balance tx-sender (+ user-balance amount))
            ;; Update global staked amount
            (var-set total-staked (- (var-get total-staked) amount))
            (print {
                type: "unstake",
                user: tx-sender,
                amount: amount
            })
            (ok true)))
        ERR-INSUFFICIENT-STAKE))

;; Claim staking rewards
(define-public (claim-staking-rewards)
    (match (map-get? user-stakes tx-sender)
        stake-data
        (let (
            (reward-data (default-to 
                { pending-rewards: u0, lifetime-rewards: u0, last-calculation-block: block-height }
                (map-get? stake-rewards tx-sender)))
            (blocks-since-claim (- block-height (get last-calculation-block reward-data)))
            (stake-amount (get amount stake-data))
            (multiplier (get multiplier stake-data))
            (base-reward (/ (* stake-amount (var-get reward-rate-per-block) blocks-since-claim) u1000000))
            (multiplied-reward (/ (* base-reward multiplier) u100))
            (total-reward (+ (get pending-rewards reward-data) multiplied-reward))
        )
        (begin
            (asserts! (> total-reward u0) ERR-INVALID-AMOUNT)
            ;; Mint rewards if supply allows
            (try! (mint-tokens tx-sender total-reward))
            ;; Update reward tracking
            (map-set stake-rewards tx-sender {
                pending-rewards: u0,
                lifetime-rewards: (+ (get lifetime-rewards reward-data) total-reward),
                last-calculation-block: block-height
            })
            ;; Update user stake claim time
            (map-set user-stakes tx-sender (merge stake-data {
                last-reward-claim: block-height,
                total-rewards-claimed: (+ (get total-rewards-claimed stake-data) total-reward)
            }))
            (print {
                type: "rewards-claimed",
                user: tx-sender,
                amount: total-reward,
                lifetime-rewards: (+ (get lifetime-rewards reward-data) total-reward)
            })
            (ok total-reward)))
        ERR-INSUFFICIENT-STAKE))

;; Reward teaching session completion
(define-public (reward-teaching (teacher principal) (session-count uint) (rating uint))
    (let (
        (base-reward (* session-count TEACHING-REWARD))
        (bonus-reward (if (is-eq rating u5) RATING-BONUS u0))
        (total-reward (+ base-reward bonus-reward))
        (activity-data (default-to
            { sessions-taught: u0, sessions-learned: u0, total-teaching-rewards: u0,
              total-learning-rewards: u0, rating-bonus-rewards: u0, referral-rewards: u0,
              governance-rewards: u0, last-activity-block: block-height }
            (map-get? user-activity teacher)))
    )
    (begin
        (asserts! (is-authorized-caller) ERR-NOT-AUTHORIZED)
        (asserts! (> session-count u0) ERR-INVALID-AMOUNT)
        ;; Mint reward tokens
        (try! (mint-tokens teacher total-reward))
        ;; Update activity tracking
        (map-set user-activity teacher (merge activity-data {
            sessions-taught: (+ (get sessions-taught activity-data) session-count),
            total-teaching-rewards: (+ (get total-teaching-rewards activity-data) base-reward),
            rating-bonus-rewards: (+ (get rating-bonus-rewards activity-data) bonus-reward),
            last-activity-block: block-height
        }))
        ;; Update platform stats
        (update-platform-stat "total-sessions" session-count)
        (update-platform-stat "total-rewards-paid" total-reward)
        (print {
            type: "teaching-reward",
            teacher: teacher,
            sessions: session-count,
            rating: rating,
            base-reward: base-reward,
            bonus-reward: bonus-reward,
            total-reward: total-reward
        })
        (ok total-reward))))

;; Reward learning session completion
(define-public (reward-learning (learner principal) (session-count uint))
    (let (
        (total-reward (* session-count LEARNING-REWARD))
        (activity-data (default-to
            { sessions-taught: u0, sessions-learned: u0, total-teaching-rewards: u0,
              total-learning-rewards: u0, rating-bonus-rewards: u0, referral-rewards: u0,
              governance-rewards: u0, last-activity-block: block-height }
            (map-get? user-activity learner)))
    )
    (begin
        (asserts! (is-authorized-caller) ERR-NOT-AUTHORIZED)
        (asserts! (> session-count u0) ERR-INVALID-AMOUNT)
        ;; Mint reward tokens
        (try! (mint-tokens learner total-reward))
        ;; Update activity tracking
        (map-set user-activity learner (merge activity-data {
            sessions-learned: (+ (get sessions-learned activity-data) session-count),
            total-learning-rewards: (+ (get total-learning-rewards activity-data) total-reward),
            last-activity-block: block-height
        }))
        (print {
            type: "learning-reward",
            learner: learner,
            sessions: session-count,
            reward: total-reward
        })
        (ok total-reward))))

;; Referral rewards
(define-public (reward-referral (referrer principal) (referred principal))
    (let (
        (referral-data (default-to
            { referrer: none, referrals-count: u0, total-referral-rewards: u0 }
            (map-get? user-referrals referrer)))
        (activity-data (default-to
            { sessions-taught: u0, sessions-learned: u0, total-teaching-rewards: u0,
              total-learning-rewards: u0, rating-bonus-rewards: u0, referral-rewards: u0,
              governance-rewards: u0, last-activity-block: block-height }
            (map-get? user-activity referrer)))
    )
    (begin
        (asserts! (is-authorized-caller) ERR-NOT-AUTHORIZED)
        (asserts! (not (is-eq referrer referred)) ERR-INVALID-RECIPIENT)
        ;; Mint referral reward
        (try! (mint-tokens referrer REFERRAL-REWARD))
        ;; Update referral tracking
        (map-set user-referrals referrer (merge referral-data {
            referrals-count: (+ (get referrals-count referral-data) u1),
            total-referral-rewards: (+ (get total-referral-rewards referral-data) REFERRAL-REWARD)
        }))
        ;; Set referrer for new user
        (map-set user-referrals referred {
            referrer: (some referrer),
            referrals-count: u0,
            total-referral-rewards: u0
        })
        ;; Update activity
        (map-set user-activity referrer (merge activity-data {
            referral-rewards: (+ (get referral-rewards activity-data) REFERRAL-REWARD),
            last-activity-block: block-height
        }))
        (print {
            type: "referral-reward",
            referrer: referrer,
            referred: referred,
            reward: REFERRAL-REWARD
        })
        (ok true))))

;; Governance participation rewards
(define-public (reward-governance (participant principal) (action-type uint))
    (let (
        (governance-data (default-to
            { proposals-voted: u0, proposals-created: u0, voting-power: u0, last-participation-block: u0 }
            (map-get? governance-participation participant)))
        (activity-data (default-to
            { sessions-taught: u0, sessions-learned: u0, total-teaching-rewards: u0,
              total-learning-rewards: u0, rating-bonus-rewards: u0, referral-rewards: u0,
              governance-rewards: u0, last-activity-block: block-height }
            (map-get? user-activity participant)))
    )
    (begin
        (asserts! (is-authorized-caller) ERR-NOT-AUTHORIZED)
        ;; Mint governance reward
        (try! (mint-tokens participant GOVERNANCE-REWARD))
        ;; Update governance tracking
        (map-set governance-participation participant (merge governance-data {
            proposals-voted: (if (is-eq action-type u1) (+ (get proposals-voted governance-data) u1) (get proposals-voted governance-data)),
            proposals-created: (if (is-eq action-type u2) (+ (get proposals-created governance-data) u1) (get proposals-created governance-data)),
            voting-power: (calculate-voting-power participant),
            last-participation-block: block-height
        }))
        ;; Update activity
        (map-set user-activity participant (merge activity-data {
            governance-rewards: (+ (get governance-rewards activity-data) GOVERNANCE-REWARD),
            last-activity-block: block-height
        }))
        (print {
            type: "governance-reward",
            participant: participant,
            action-type: action-type,
            reward: GOVERNANCE-REWARD
        })
        (ok true))))

;; Administrative Functions

;; Mint tokens (admin only)
(define-public (mint-tokens (recipient principal) (amount uint))
    (let (
        (current-supply (var-get total-supply))
        (new-supply (+ current-supply amount))
        (recipient-balance (unwrap! (get-balance recipient) ERR-INVALID-RECIPIENT))
    )
    (begin
        (asserts! (is-authorized-minter) ERR-NOT-AUTHORIZED)
        (asserts! (<= new-supply MAX-SUPPLY) ERR-MAX-SUPPLY-REACHED)
        (asserts! (> amount u0) ERR-INVALID-AMOUNT)
        ;; Update supply and balance
        (var-set total-supply new-supply)
        (set-balance recipient (+ recipient-balance amount))
        (print {
            type: "mint",
            recipient: recipient,
            amount: amount,
            new-supply: new-supply
        })
        (ok true))))

;; Burn tokens
(define-public (burn-tokens (amount uint))
    (let (
        (user-balance (unwrap! (get-balance tx-sender) ERR-INSUFFICIENT-BALANCE))
        (current-supply (var-get total-supply))
    )
    (begin
        (asserts! (>= user-balance amount) ERR-INSUFFICIENT-BALANCE)
        (asserts! (> amount u0) ERR-INVALID-AMOUNT)
        ;; Update balance and supply
        (set-balance tx-sender (- user-balance amount))
        (var-set total-supply (- current-supply amount))
        (print {
            type: "burn",
            user: tx-sender,
            amount: amount,
            new-supply: (- current-supply amount)
        })
        (ok true))))

;; Set contract owner (admin only)
(define-public (set-contract-owner (new-owner principal))
    (begin
        (asserts! (is-eq tx-sender (var-get contract-owner)) ERR-NOT-AUTHORIZED)
        (var-set contract-owner new-owner)
        (ok true)))

;; Private Helper Functions

;; Calculate staking multiplier based on lock period
(define-private (calculate-stake-multiplier (lock-blocks uint))
    (if (>= lock-blocks u1440) ;; 10 days
        u200 ;; 2x multiplier
        (if (>= lock-blocks u720) ;; 5 days
            u150 ;; 1.5x multiplier
            u100))) ;; 1x multiplier

;; Calculate voting power based on token holdings and activity
(define-private (calculate-voting-power (user principal))
    (let (
        (balance (default-to u0 (unwrap-panic (get-balance user))))
        (stake-data (map-get? user-stakes user))
        (activity-data (default-to
            { sessions-taught: u0, sessions-learned: u0, total-teaching-rewards: u0,
              total-learning-rewards: u0, rating-bonus-rewards: u0, referral-rewards: u0,
              governance-rewards: u0, last-activity-block: u0 }
            (map-get? user-activity user)))
    )
    (+ balance 
       (default-to u0 (get amount stake-data))
       (/ (+ (get sessions-taught activity-data) (get sessions-learned activity-data)) u10))))

;; Check if caller is authorized for platform operations
(define-private (is-authorized-caller)
    (is-eq tx-sender (var-get contract-owner)))

;; Check if caller is authorized to mint tokens
(define-private (is-authorized-minter)
    (is-eq tx-sender (var-get contract-owner)))

;; Update platform statistics
(define-private (update-platform-stat (stat-name (string-ascii 20)) (increment uint))
    (let (
        (current-value (default-to u0 (map-get? platform-stats stat-name)))
    )
    (map-set platform-stats stat-name (+ current-value increment))))

;; Read-Only Functions

;; Get user stake information
(define-read-only (get-user-stake (user principal))
    (map-get? user-stakes user))

;; Get user reward information
(define-read-only (get-user-rewards (user principal))
    (map-get? stake-rewards user))

;; Get user activity information
(define-read-only (get-user-activity (user principal))
    (map-get? user-activity user))

;; Get user referral information
(define-read-only (get-user-referrals (user principal))
    (map-get? user-referrals user))

;; Get governance participation
(define-read-only (get-governance-participation (user principal))
    (map-get? governance-participation user))

;; Get platform statistics
(define-read-only (get-platform-stat (stat-name (string-ascii 20)))
    (default-to u0 (map-get? platform-stats stat-name)))

;; Get total staked amount
(define-read-only (get-total-staked)
    (var-get total-staked))

;; Get current reward rate
(define-read-only (get-reward-rate)
    (var-get reward-rate-per-block))

;; Calculate pending rewards for user
(define-read-only (get-pending-rewards (user principal))
    (match (map-get? user-stakes user)
        stake-data
        (let (
            (reward-data (default-to 
                { pending-rewards: u0, lifetime-rewards: u0, last-calculation-block: block-height }
                (map-get? stake-rewards user)))
            (blocks-since-claim (- block-height (get last-calculation-block reward-data)))
            (stake-amount (get amount stake-data))
            (multiplier (get multiplier stake-data))
            (base-reward (/ (* stake-amount (var-get reward-rate-per-block) blocks-since-claim) u1000000))
            (multiplied-reward (/ (* base-reward multiplier) u100))
        )
        (+ (get pending-rewards reward-data) multiplied-reward))
        u0))

