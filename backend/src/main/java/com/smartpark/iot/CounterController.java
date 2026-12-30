package com.smartpark.iot;

import com.smartpark.iot.dto.VehicleCountResponse;
import io.swagger.v3.oas.annotations.Operation;
import io.swagger.v3.oas.annotations.tags.Tag;
import org.springframework.security.access.prepost.PreAuthorize;
import org.springframework.web.bind.annotation.*;

@RestController
@RequestMapping("/api/lots")
@Tag(name = "IoT")
public class CounterController {

    private final CounterService counterService;

    public CounterController(CounterService counterService) {
        this.counterService = counterService;
    }

    @GetMapping("/{lotId}/vehicles")
    @PreAuthorize("hasAnyRole('OPERATER','ADMINISTRATOR')")
    @Operation(summary = "Broj vozila na lokaciji", description = "Po brojacu na ulazu i izlazu")
    public VehicleCountResponse vehicles(@PathVariable Long lotId) {
        return counterService.vehicles(lotId);
    }
}
