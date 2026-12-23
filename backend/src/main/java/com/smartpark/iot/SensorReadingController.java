package com.smartpark.iot;

import com.smartpark.iot.dto.SensorReadingResponse;
import io.swagger.v3.oas.annotations.Operation;
import io.swagger.v3.oas.annotations.tags.Tag;
import org.springframework.security.access.prepost.PreAuthorize;
import org.springframework.web.bind.annotation.*;

import java.util.List;

@RestController
@RequestMapping("/api/spots")
@Tag(name = "IoT")
public class SensorReadingController {

    private final SensorHistoryService historyService;

    public SensorReadingController(SensorHistoryService historyService) {
        this.historyService = historyService;
    }

    @GetMapping("/{spotId}/readings")
    @PreAuthorize("hasAnyRole('OPERATER','ADMINISTRATOR')")
    @Operation(summary = "Istorija ocitavanja mesta",
            description = "Zauzeto/slobodno, najnovije prvo, bez heartbeat poruka. limit je od 1 do 200")
    public List<SensorReadingResponse> history(@PathVariable Long spotId,
                                               @RequestParam(defaultValue = "50") int limit) {
        return historyService.forSpot(spotId, limit);
    }
}
