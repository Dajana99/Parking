package com.smartpark.subscription;

import com.smartpark.common.exception.ConflictException;
import com.smartpark.common.exception.ForbiddenException;
import com.smartpark.common.exception.NotFoundException;
import com.smartpark.common.exception.PaymentDeclinedException;
import com.smartpark.lot.ParkingLot;
import com.smartpark.lot.ParkingLotService;
import com.smartpark.payment.Payment;
import com.smartpark.payment.PaymentRepository;
import com.smartpark.payment.PaymentSimulator;
import com.smartpark.subscription.dto.BuySubscriptionRequest;
import com.smartpark.subscription.dto.PlanRequest;
import com.smartpark.subscription.dto.PlanResponse;
import com.smartpark.subscription.dto.SubscriptionResponse;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.time.Clock;
import java.time.Duration;
import java.time.Instant;
import java.util.List;
import java.util.Optional;

/**
 * Pretplate: FR-20 (kupovina uz simulirano placanje), FR-21 (period vazenja i status),
 * FR-22 (tipovi pretplata). Pravilo obracuna: vazeca pretplata za lokaciju pokriva celu cenu
 * parkiranja na toj lokaciji (kazne se i dalje placaju).
 */
@Service
public class SubscriptionService {

    private final SubscriptionPlanRepository planRepository;
    private final SubscriptionRepository subscriptionRepository;
    private final ParkingLotService lotService;
    private final PaymentRepository paymentRepository;
    private final PaymentSimulator simulator;
    private final Clock clock;

    public SubscriptionService(SubscriptionPlanRepository planRepository,
                               SubscriptionRepository subscriptionRepository,
                               ParkingLotService lotService,
                               PaymentRepository paymentRepository,
                               PaymentSimulator simulator,
                               Clock clock) {
        this.planRepository = planRepository;
        this.subscriptionRepository = subscriptionRepository;
        this.lotService = lotService;
        this.paymentRepository = paymentRepository;
        this.simulator = simulator;
        this.clock = clock;
    }

    // ------------------------------------------------------------------ FR-22: tipovi pretplata

    /** Vozac vidi samo aktivne planove aktivnih lokacija; administrator moze i sve. */
    @Transactional(readOnly = true)
    public List<PlanResponse> listPlans(Long lotId, boolean includeInactive) {
        return planRepository.findAllWithLot().stream()
                .filter(p -> lotId == null || p.getLot().getId().equals(lotId))
                .filter(p -> includeInactive || (p.isActive() && p.getLot().isActive()))
                .map(PlanResponse::from)
                .toList();
    }

    @Transactional
    public PlanResponse createPlan(PlanRequest req) {
        SubscriptionPlan p = new SubscriptionPlan();
        apply(p, req);
        return PlanResponse.from(planRepository.save(p));
    }

    /** Izmena vazi za buduce kupovine; vec kupljene pretplate zadrzavaju svoj period. */
    @Transactional
    public PlanResponse updatePlan(Long planId, PlanRequest req) {
        SubscriptionPlan p = getPlan(planId);
        apply(p, req);
        return PlanResponse.from(p);
    }

    private void apply(SubscriptionPlan p, PlanRequest req) {
        ParkingLot lot = lotService.getEntity(req.lotId());
        p.setLot(lot);
        p.setName(req.name().trim());
        p.setDurationDays(req.durationDays());
        p.setPrice(req.price());
        p.setActive(req.active() == null || req.active());
    }

    // ------------------------------------------------------------------ FR-20: kupovina

    @Transactional
    public SubscriptionResponse buy(Long userId, BuySubscriptionRequest req) {
        SubscriptionPlan plan = getPlan(req.planId());
        if (!plan.isActive() || !plan.getLot().isActive()) {
            throw new ConflictException("Ovaj tip pretplate trenutno nije u ponudi");
        }
        Instant now = clock.instant();
        if (subscriptionRepository.existsActiveForLot(userId, plan.getLot().getId(), now)) {
            throw new ConflictException("Vec imate aktivnu pretplatu za ovu lokaciju");
        }

        PaymentSimulator.Result result = simulator.charge(plan.getPrice(), req.declineRequested());
        if (!result.success()) {
            // nista se ne cuva - vozac jednostavno pokusa ponovo
            throw new PaymentDeclinedException(result.failureReason());
        }

        Subscription s = new Subscription();
        s.setUserId(userId);
        s.setPlan(plan);
        s.setStartDate(now);
        s.setEndDate(now.plus(Duration.ofDays(plan.getDurationDays())));
        subscriptionRepository.save(s);
        paymentRepository.save(Payment.forSubscription(s.getId(), plan.getPrice()));
        return SubscriptionResponse.from(s);
    }

    /** Otkazivanje bez povracaja novca (simulacija). */
    @Transactional
    public SubscriptionResponse cancel(Long userId, Long subscriptionId) {
        Subscription s = subscriptionRepository.findById(subscriptionId)
                .orElseThrow(() -> new NotFoundException("Pretplata " + subscriptionId + " ne postoji"));
        if (!userId.equals(s.getUserId())) {
            throw new ForbiddenException("Mozete otkazati samo sopstvenu pretplatu");
        }
        s.transitionTo(SubscriptionStatus.OTKAZANA);
        return SubscriptionResponse.from(s);
    }

    @Transactional(readOnly = true)
    public List<SubscriptionResponse> mySubscriptions(Long userId) {
        return subscriptionRepository.findByUser(userId).stream().map(SubscriptionResponse::from).toList();
    }

    // ------------------------------------------------------------------ za druge module

    /** FR-16: ID pretplate koja pokriva parkiranje vozaca na lokaciji u datom trenutku. */
    @Transactional(readOnly = true)
    public Optional<Long> findCoveringSubscriptionId(Long userId, Long lotId, Instant at) {
        if (userId == null) {
            return Optional.empty();
        }
        return subscriptionRepository.findCovering(userId, lotId, at).stream()
                .findFirst()
                .map(Subscription::getId);
    }

    /** FR-21: poziva SubscriptionScheduler. */
    @Transactional
    public int expireOverdue() {
        List<Subscription> overdue = subscriptionRepository
                .findByStatusAndEndDateLessThanEqual(SubscriptionStatus.AKTIVNA, clock.instant());
        overdue.forEach(s -> s.transitionTo(SubscriptionStatus.ISTEKLA));
        return overdue.size();
    }

    /** FR-04: pri brisanju naloga aktivne pretplate se otkazuju. */
    @Transactional
    public void cancelAllActive(Long userId) {
        subscriptionRepository.findByUserIdAndStatus(userId, SubscriptionStatus.AKTIVNA)
                .forEach(s -> s.transitionTo(SubscriptionStatus.OTKAZANA));
    }

    private SubscriptionPlan getPlan(Long planId) {
        return planRepository.findById(planId)
                .orElseThrow(() -> new NotFoundException("Tip pretplate " + planId + " ne postoji"));
    }
}
