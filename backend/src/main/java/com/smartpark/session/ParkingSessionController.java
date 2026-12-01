package com.smartpark.session;

import com.smartpark.common.security.CurrentUserService;
import com.smartpark.session.dto.ResolveSessionRequest;
import com.smartpark.session.dto.SessionResponse;
import com.smartpark.session.dto.StartSessionRequest;
import io.swagger.v3.oas.annotations.Operation;
import io.swagger.v3.oas.annotations.tags.Tag;
import jakarta.validation.Valid;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.security.access.prepost.PreAuthorize;
import org.springframework.web.bind.annotation.*;

import java.util.List;

@RestController
@RequestMapping("/api/sessions")
@Tag(name = "Parkiranje")
public class ParkingSessionController {

    private final ParkingSessionService sessionService;
    private final CurrentUserService currentUser;

    public ParkingSessionController(ParkingSessionService sessionService, CurrentUserService currentUser) {
        this.sessionService = sessionService;
        this.currentUser = currentUser;
    }

    /** FR-13 */
    @PostMapping("/start")
    @PreAuthorize("hasRole('VOZAC')")
    @Operation(summary = "Pocetak parkiranja po rezervaciji",
            description = "201; 403 tudja rezervacija; 409 van vremenskog prozora ili nedozvoljen prelaz")
    public ResponseEntity<SessionResponse> start(@Valid @RequestBody StartSessionRequest req) {
        return ResponseEntity.status(HttpStatus.CREATED)
                .body(sessionService.start(currentUser.currentUserId(), req.reservationId()));
    }

    /** FR-14 */
    @PostMapping("/{id}/end")
    @PreAuthorize("hasRole('VOZAC')")
    @Operation(summary = "Zavrsetak parkiranja i obracun",
            description = "Vraca iznos za placanje; 409 ako parkiranje nije u toku")
    public SessionResponse end(@PathVariable Long id) {
        return sessionService.end(currentUser.currentUserId(), id);
    }

    @GetMapping("/my")
    @PreAuthorize("hasRole('VOZAC')")
    @Operation(summary = "Moja parkiranja")
    public List<SessionResponse> my() {
        return sessionService.mySessions(currentUser.currentUserId());
    }

    @GetMapping("/{id}")
    @PreAuthorize("isAuthenticated()")
    public SessionResponse get(@PathVariable Long id) {
        return sessionService.getForUser(id, currentUser.currentUserId(), currentUser.isStaff());
    }

    /** Operater: otvorena parkiranja; ?status=PLACANJE_NEUSPESNO za slucajeve koje treba obraditi. */
    @GetMapping
    @PreAuthorize("hasAnyRole('OPERATER','ADMINISTRATOR')")
    public List<SessionResponse> search(@RequestParam(required = false) SessionStatus status) {
        return sessionService.search(status);
    }

    /** FR-18 */
    @PostMapping("/{id}/resolve")
    @PreAuthorize("hasAnyRole('OPERATER','ADMINISTRATOR')")
    @Operation(summary = "Operater zatvara slucaj neuspesnog placanja",
            description = "PLACANJE_NEUSPESNO -> ZAVRSENA; 409 za drugo stanje")
    public SessionResponse resolve(@PathVariable Long id, @Valid @RequestBody ResolveSessionRequest req) {
        return sessionService.resolve(id, currentUser.currentUserId(), req.note());
    }
}
