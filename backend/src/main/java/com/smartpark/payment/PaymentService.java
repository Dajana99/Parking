package com.smartpark.payment;

import com.smartpark.common.exception.ConflictException;
import com.smartpark.payment.dto.PaymentRequest;
import com.smartpark.payment.dto.PaymentResponse;
import com.smartpark.penalty.Penalty;
import com.smartpark.penalty.PenaltyService;
import com.smartpark.penalty.PenaltyStatus;
import com.smartpark.session.ParkingSession;
import com.smartpark.session.ParkingSessionService;
import com.smartpark.session.SessionStatus;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.util.List;

/**
 * FR-17, FR-18, FR-24: simulirano placanje parkiranja i kazni.
 * Neuspeh se NE baca kao izuzetak, jer bi se tada ponistio i zapis o pokusaju i prelaz
 * u PLACANJE_NEUSPESNO - umesto toga odgovor ima status NEUSPESNO.
 */
@Service
public class PaymentService {

    private final PaymentRepository paymentRepository;
    private final ParkingSessionService sessionService;
    private final PenaltyService penaltyService;
    private final PaymentSimulator simulator;

    public PaymentService(PaymentRepository paymentRepository,
                          ParkingSessionService sessionService,
                          PenaltyService penaltyService,
                          PaymentSimulator simulator) {
        this.paymentRepository = paymentRepository;
        this.sessionService = sessionService;
        this.penaltyService = penaltyService;
        this.simulator = simulator;
    }

    @Transactional
    public PaymentResponse pay(Long userId, PaymentRequest req) {
        if (req.sessionId() != null) {
            return paySession(userId, req.sessionId(), req.declineRequested());
        }
        return payPenalty(userId, req.penaltyId(), req.declineRequested());
    }

    PaymentResponse paySession(Long userId, Long sessionId, boolean simulateDecline) {
        ParkingSession s = sessionService.getOwned(sessionId, userId);
        if (s.getStatus() == SessionStatus.ZAVRSENA) {
            throw new ConflictException("Parkiranje je vec placeno");
        }
        if (!s.isAwaitingPayment()) {
            throw new ConflictException("Parkiranje je jos u toku - placanje je moguce posle zavrsetka");
        }

        PaymentSimulator.Result result = simulator.charge(s.getAmount(), simulateDecline);
        Payment payment = paymentRepository.save(
                Payment.forSession(s.getId(), s.getAmount(), result.success(), result.failureReason()));

        if (result.success()) {
            sessionService.markPaid(s);              // AKTIVNA / PLACANJE_NEUSPESNO -> ZAVRSENA
        } else {
            sessionService.markPaymentFailed(s);     // AKTIVNA -> PLACANJE_NEUSPESNO
        }
        return PaymentResponse.from(payment);
    }

    /** FR-24: kazna ostaje NEPLACENA dok placanje ne uspe. */
    PaymentResponse payPenalty(Long userId, Long penaltyId, boolean simulateDecline) {
        Penalty p = penaltyService.getOwned(penaltyId, userId);
        if (p.getStatus() != PenaltyStatus.NEPLACENA) {
            throw new ConflictException(p.getStatus() == PenaltyStatus.PLACENA
                    ? "Kazna je vec placena"
                    : "Kazna je ponistena i ne placa se");
        }

        PaymentSimulator.Result result = simulator.charge(p.getAmount(), simulateDecline);
        Payment payment = paymentRepository.save(
                Payment.forPenalty(p.getId(), p.getAmount(), result.success(), result.failureReason()));
        if (result.success()) {
            p.markPaid();
        }
        return PaymentResponse.from(payment);
    }

    @Transactional(readOnly = true)
    public List<PaymentResponse> myPayments(Long userId) {
        return paymentRepository.findByUser(userId).stream().map(PaymentResponse::from).toList();
    }
}
