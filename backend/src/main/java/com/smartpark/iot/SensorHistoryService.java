package com.smartpark.iot;

import com.smartpark.common.exception.BadRequestException;
import com.smartpark.common.exception.NotFoundException;
import com.smartpark.iot.dto.SensorReadingResponse;
import com.smartpark.lot.ParkingSpotRepository;
import org.springframework.data.domain.PageRequest;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.util.List;

/** Istorija ocitavanja jednog mesta, za operatera. */
@Service
public class SensorHistoryService {

    static final int MAX_LIMIT = 200;

    private final SensorReadingRepository readingRepository;
    private final ParkingSpotRepository spotRepository;

    public SensorHistoryService(SensorReadingRepository readingRepository, ParkingSpotRepository spotRepository) {
        this.readingRepository = readingRepository;
        this.spotRepository = spotRepository;
    }

    @Transactional(readOnly = true)
    public List<SensorReadingResponse> forSpot(Long spotId, int limit) {
        if (limit < 1 || limit > MAX_LIMIT) {
            throw new BadRequestException("Parametar 'limit' mora biti od 1 do " + MAX_LIMIT);
        }
        if (!spotRepository.existsById(spotId)) {
            throw new NotFoundException("Parking mesto " + spotId + " ne postoji");
        }
        // heartbeat stize na svakih 60 s i ne menja stanje, pa bi samo zatrpao istoriju
        return readingRepository.findBySpotIdAndKindOrderByReceivedAtDescIdDesc(
                        spotId, ReadingKind.ZAUZETOST, PageRequest.of(0, limit))
                .stream().map(SensorReadingResponse::from).toList();
    }
}
