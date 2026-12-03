package com.smartpark.subscription;

import com.smartpark.common.security.CurrentUserService;
import com.smartpark.subscription.dto.BuySubscriptionRequest;
import com.smartpark.subscription.dto.PlanRequest;
import com.smartpark.subscription.dto.PlanResponse;
import com.smartpark.subscription.dto.SubscriptionResponse;
import io.swagger.v3.oas.annotations.Operation;
import io.swagger.v3.oas.annotations.tags.Tag;
import jakarta.validation.Valid;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.security.access.prepost.PreAuthorize;
import org.springframework.web.bind.annotation.*;

import java.util.List;

@RestController
@Tag(name = "Pretplate")
public class SubscriptionController {

    private final SubscriptionService subscriptionService;
    private final CurrentUserService currentUser;

    public SubscriptionController(SubscriptionService subscriptionService, CurrentUserService currentUser) {
        this.subscriptionService = subscriptionService;
        this.currentUser = currentUser;
    }

    // ------------------------------------------------------------------ FR-22: tipovi pretplata

    @GetMapping("/api/subscription-plans")
    @PreAuthorize("isAuthenticated()")
    @Operation(summary = "Tipovi pretplata", description = "includeInactive=true vazi samo za administratora")
    public List<PlanResponse> plans(@RequestParam(required = false) Long lotId,
                                    @RequestParam(defaultValue = "false") boolean includeInactive) {
        return subscriptionService.listPlans(lotId, includeInactive && currentUser.isAdmin());
    }

    @PostMapping("/api/subscription-plans")
    @PreAuthorize("hasRole('ADMINISTRATOR')")
    public ResponseEntity<PlanResponse> createPlan(@Valid @RequestBody PlanRequest req) {
        return ResponseEntity.status(HttpStatus.CREATED).body(subscriptionService.createPlan(req));
    }

    @PutMapping("/api/subscription-plans/{id}")
    @PreAuthorize("hasRole('ADMINISTRATOR')")
    @Operation(summary = "Izmena ili deaktivacija tipa pretplate (active=false)")
    public PlanResponse updatePlan(@PathVariable Long id, @Valid @RequestBody PlanRequest req) {
        return subscriptionService.updatePlan(id, req);
    }

    // ------------------------------------------------------------------ FR-20, FR-21

    @PostMapping("/api/subscriptions")
    @PreAuthorize("hasRole('VOZAC')")
    @Operation(summary = "Kupovina pretplate uz simulirano placanje",
            description = "201; 402 odbijena kartica; 409 vec postoji aktivna pretplata za lokaciju")
    public ResponseEntity<SubscriptionResponse> buy(@Valid @RequestBody BuySubscriptionRequest req) {
        return ResponseEntity.status(HttpStatus.CREATED)
                .body(subscriptionService.buy(currentUser.currentUserId(), req));
    }

    @GetMapping("/api/subscriptions/my")
    @PreAuthorize("hasRole('VOZAC')")
    public List<SubscriptionResponse> my() {
        return subscriptionService.mySubscriptions(currentUser.currentUserId());
    }

    @PostMapping("/api/subscriptions/{id}/cancel")
    @PreAuthorize("hasRole('VOZAC')")
    public SubscriptionResponse cancel(@PathVariable Long id) {
        return subscriptionService.cancel(currentUser.currentUserId(), id);
    }
}
