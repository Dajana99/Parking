package com.smartpark.history;

import com.smartpark.common.security.CurrentUserService;
import com.smartpark.payment.PaymentService;
import com.smartpark.penalty.PenaltyService;
import com.smartpark.session.ParkingSessionService;
import com.smartpark.subscription.SubscriptionService;
import io.swagger.v3.oas.annotations.Operation;
import io.swagger.v3.oas.annotations.tags.Tag;
import org.springframework.security.access.prepost.PreAuthorize;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RestController;

@RestController
@Tag(name = "Moj nalog")
public class HistoryController {

    private final ParkingSessionService sessionService;
    private final PaymentService paymentService;
    private final PenaltyService penaltyService;
    private final SubscriptionService subscriptionService;
    private final CurrentUserService currentUser;

    public HistoryController(ParkingSessionService sessionService,
                             PaymentService paymentService,
                             PenaltyService penaltyService,
                             SubscriptionService subscriptionService,
                             CurrentUserService currentUser) {
        this.sessionService = sessionService;
        this.paymentService = paymentService;
        this.penaltyService = penaltyService;
        this.subscriptionService = subscriptionService;
        this.currentUser = currentUser;
    }

    /** FR-19 */
    @GetMapping("/api/me/history")
    @PreAuthorize("hasRole('VOZAC')")
    @Operation(summary = "Moja istorija", description = "Parkiranja, placanja, kazne i pretplate, najnovije prvo")
    public HistoryResponse history() {
        Long userId = currentUser.currentUserId();
        return new HistoryResponse(
                sessionService.mySessions(userId),
                paymentService.myPayments(userId),
                penaltyService.myPenalties(userId),
                subscriptionService.mySubscriptions(userId));
    }
}
