package com.smartpark.user;

import com.smartpark.auth.dto.UserResponse;
import com.smartpark.common.exception.BadRequestException;
import com.smartpark.common.exception.ConflictException;
import com.smartpark.common.exception.NotFoundException;
import com.smartpark.penalty.PenaltyRepository;
import com.smartpark.reservation.Reservation;
import com.smartpark.reservation.ReservationRepository;
import com.smartpark.reservation.ReservationService;
import com.smartpark.reservation.ReservationStatus;
import com.smartpark.session.ParkingSessionRepository;
import com.smartpark.subscription.SubscriptionService;
import com.smartpark.user.dto.UpdateProfileRequest;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.util.EnumSet;
import java.util.List;

/**
 * FR-04: izmena profila i brisanje sopstvenog naloga (spec. 8.2).
 *
 * Brisanje: licni podaci (ime, e-mail, hes lozinke) se brisu zajedno sa redom u users,
 * registarske oznake se anonimizuju, a veze rezervacija i pretplata sa korisnikom postaju NULL
 * (ON DELETE SET NULL u bazi) - iznosi ostaju u izvestajima. Nalog sa parkiranjem u toku,
 * neplacenim parkiranjem ili neplacenom kaznom ne moze da se obrise.
 */
@Service
public class AccountService {

    static final String ANONYMIZED_PLATE = "OBRISANO";

    private final UserRepository userRepository;
    private final PasswordEncoder passwordEncoder;
    private final ParkingSessionRepository sessionRepository;
    private final PenaltyRepository penaltyRepository;
    private final ReservationRepository reservationRepository;
    private final ReservationService reservationService;
    private final SubscriptionService subscriptionService;

    public AccountService(UserRepository userRepository,
                          PasswordEncoder passwordEncoder,
                          ParkingSessionRepository sessionRepository,
                          PenaltyRepository penaltyRepository,
                          ReservationRepository reservationRepository,
                          ReservationService reservationService,
                          SubscriptionService subscriptionService) {
        this.userRepository = userRepository;
        this.passwordEncoder = passwordEncoder;
        this.sessionRepository = sessionRepository;
        this.penaltyRepository = penaltyRepository;
        this.reservationRepository = reservationRepository;
        this.reservationService = reservationService;
        this.subscriptionService = subscriptionService;
    }

    @Transactional
    public UserResponse updateProfile(Long userId, UpdateProfileRequest req) {
        User user = getUser(userId);
        user.setName(req.name().trim());

        if (req.newPassword() != null && !req.newPassword().isBlank()) {
            if (req.currentPassword() == null
                    || !passwordEncoder.matches(req.currentPassword(), user.getPasswordHash())) {
                throw new BadRequestException("Trenutna lozinka nije ispravna.");
            }
            user.setPasswordHash(passwordEncoder.encode(req.newPassword()));
        }
        return UserResponse.from(user);
    }

    @Transactional
    public void deleteOwnAccount(Long userId, String password) {
        User user = getUser(userId);
        if (!passwordEncoder.matches(password, user.getPasswordHash())) {
            throw new BadRequestException("Lozinka nije ispravna.");
        }
        if (user.getRole().getName() == RoleName.ADMINISTRATOR
                && userRepository.countByRole_Name(RoleName.ADMINISTRATOR) <= 1) {
            throw new ConflictException("Poslednji administrator ne moze da obrise svoj nalog.");
        }
        if (sessionRepository.existsOpenForUser(userId)) {
            throw new ConflictException("Nalog ne moze da se obrise dok imate parkiranje u toku ili neplaceno parkiranje.");
        }
        if (penaltyRepository.existsUnpaidForUser(userId)) {
            throw new ConflictException("Nalog ne moze da se obrise dok imate neplacenu kaznu.");
        }

        // buduce rezervacije se otkazuju da bi mesta bila slobodna
        List<Reservation> live = reservationRepository.findByUserIdAndStatusIn(
                userId, EnumSet.of(ReservationStatus.KREIRANA, ReservationStatus.POTVRDJENA));
        for (Reservation r : live) {
            reservationService.cancel(r.getId(), userId);
        }
        subscriptionService.cancelAllActive(userId);

        reservationRepository.anonymizePlates(userId, ANONYMIZED_PLATE);
        userRepository.deleteById(userId);
        userRepository.flush();
    }

    private User getUser(Long userId) {
        return userRepository.findById(userId)
                .orElseThrow(() -> new NotFoundException("Nalog ne postoji."));
    }
}
