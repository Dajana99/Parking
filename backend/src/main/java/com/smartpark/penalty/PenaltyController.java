package com.smartpark.penalty;

import com.smartpark.common.security.CurrentUserService;
import com.smartpark.penalty.dto.PenaltyResponse;
import com.smartpark.penalty.dto.VoidPenaltyRequest;
import io.swagger.v3.oas.annotations.Operation;
import io.swagger.v3.oas.annotations.tags.Tag;
import jakarta.validation.Valid;
import org.springframework.security.access.prepost.PreAuthorize;
import org.springframework.web.bind.annotation.*;

import java.util.List;

/** Placanje kazne ide preko POST /api/payments sa {"penaltyId": ...}. */
@RestController
@RequestMapping("/api/penalties")
@Tag(name = "Kazne")
public class PenaltyController {

    private final PenaltyService penaltyService;
    private final CurrentUserService currentUser;

    public PenaltyController(PenaltyService penaltyService, CurrentUserService currentUser) {
        this.penaltyService = penaltyService;
        this.currentUser = currentUser;
    }

    @GetMapping("/my")
    @PreAuthorize("hasRole('VOZAC')")
    @Operation(summary = "Moje kazne")
    public List<PenaltyResponse> my() {
        return penaltyService.myPenalties(currentUser.currentUserId());
    }

    @GetMapping
    @PreAuthorize("hasAnyRole('OPERATER','ADMINISTRATOR')")
    @Operation(summary = "Kazne po statusu", description = "Podrazumevano NEPLACENA")
    public List<PenaltyResponse> search(@RequestParam(required = false) PenaltyStatus status) {
        return penaltyService.search(status);
    }

    /** FR-24 */
    @PostMapping("/{id}/void")
    @PreAuthorize("hasRole('OPERATER')")
    @Operation(summary = "Ponistavanje neosnovane kazne", description = "409 ako je kazna placena ili vec ponistena")
    public PenaltyResponse voidPenalty(@PathVariable Long id, @Valid @RequestBody VoidPenaltyRequest req) {
        return penaltyService.voidPenalty(id, currentUser.currentUserId(), req.reason());
    }
}
