package com.smartpark.payment;

import com.smartpark.common.security.CurrentUserService;
import com.smartpark.payment.dto.PaymentRequest;
import com.smartpark.payment.dto.PaymentResponse;
import io.swagger.v3.oas.annotations.Operation;
import io.swagger.v3.oas.annotations.tags.Tag;
import jakarta.validation.Valid;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.security.access.prepost.PreAuthorize;
import org.springframework.web.bind.annotation.*;

import java.util.List;

@RestController
@RequestMapping("/api/payments")
@Tag(name = "Placanje")
public class PaymentController {

    private final PaymentService paymentService;
    private final CurrentUserService currentUser;

    public PaymentController(PaymentService paymentService, CurrentUserService currentUser) {
        this.paymentService = paymentService;
        this.currentUser = currentUser;
    }

    /** FR-17, FR-18 */
    @PostMapping
    @PreAuthorize("hasRole('VOZAC')")
    @Operation(summary = "Simulirano placanje",
            description = "201 i status USPESNO ili NEUSPESNO (odbijena kartica); "
                    + "409 ako je vec placeno ili parkiranje jos traje")
    public ResponseEntity<PaymentResponse> pay(@Valid @RequestBody PaymentRequest req) {
        return ResponseEntity.status(HttpStatus.CREATED)
                .body(paymentService.pay(currentUser.currentUserId(), req));
    }

    /** FR-19 */
    @GetMapping("/my")
    @PreAuthorize("hasRole('VOZAC')")
    @Operation(summary = "Moja placanja")
    public List<PaymentResponse> my() {
        return paymentService.myPayments(currentUser.currentUserId());
    }
}
