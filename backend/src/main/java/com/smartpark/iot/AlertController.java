package com.smartpark.iot;

import com.smartpark.common.security.CurrentUserService;
import com.smartpark.iot.dto.AlertResponse;
import com.smartpark.iot.dto.CloseAlertRequest;
import io.swagger.v3.oas.annotations.Operation;
import io.swagger.v3.oas.annotations.tags.Tag;
import jakarta.validation.Valid;
import org.springframework.security.access.prepost.PreAuthorize;
import org.springframework.web.bind.annotation.*;

import java.util.List;

@RestController
@RequestMapping("/api/alerts")
@PreAuthorize("hasAnyRole('OPERATER','ADMINISTRATOR')")
@Tag(name = "IoT")
public class AlertController {

    private final AlertService alertService;
    private final CurrentUserService currentUser;

    public AlertController(AlertService alertService, CurrentUserService currentUser) {
        this.alertService = alertService;
        this.currentUser = currentUser;
    }

    @GetMapping
    @Operation(summary = "Upozorenja po statusu",
            description = "Najnovija prva. Bez statusa vraca sva nezatvorena (OTVORENO i POTVRDJENO)")
    public List<AlertResponse> search(@RequestParam(required = false) AlertStatus status) {
        return alertService.search(status);
    }

    @PostMapping("/{id}/acknowledge")
    @Operation(summary = "Potvrda da je operater video upozorenje", description = "OTVORENO -> POTVRDJENO")
    public AlertResponse acknowledge(@PathVariable Long id) {
        return alertService.acknowledge(id, currentUser.currentUserId());
    }

    @PostMapping("/{id}/close")
    @Operation(summary = "Zatvaranje upozorenja uz napomenu", description = "POTVRDJENO -> ZATVORENO")
    public AlertResponse close(@PathVariable Long id, @Valid @RequestBody CloseAlertRequest req) {
        return alertService.close(id, currentUser.currentUserId(), req.note().trim());
    }
}
