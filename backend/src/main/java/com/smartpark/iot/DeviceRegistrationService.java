package com.smartpark.iot;

import com.smartpark.lot.ParkingLot;
import com.smartpark.lot.ParkingSpot;
import org.springframework.stereotype.Service;

import java.util.List;

/**
 * Kad administrator doda mesto ili lokaciju, odmah dobijaju i svoj senzor, odnosno brojac.
 * Oznake su iste kao u migraciji V6, pa ih simulator prepoznaje. Radi u transakciji onoga ko je zove.
 */
@Service
public class DeviceRegistrationService {

    private static final String DEFAULT_COUNTER = "ulaz-1";

    private final DeviceRepository deviceRepository;

    public DeviceRegistrationService(DeviceRepository deviceRepository) {
        this.deviceRepository = deviceRepository;
    }

    public void registerSensors(List<ParkingSpot> spots) {
        deviceRepository.saveAll(spots.stream().map(DeviceRegistrationService::sensorOf).toList());
    }

    public void registerCounter(ParkingLot lot) {
        Device counter = new Device();
        counter.setCode("brojac-" + lot.getId());
        counter.setType(DeviceType.BROJAC);
        counter.setLot(lot);
        counter.setCounterCode(DEFAULT_COUNTER);
        deviceRepository.save(counter);
    }

    private static Device sensorOf(ParkingSpot spot) {
        Device sensor = new Device();
        sensor.setCode("senzor-" + spot.getId());
        sensor.setType(DeviceType.SENZOR_MESTA);
        sensor.setLot(spot.getLot());
        sensor.setSpot(spot);
        return sensor;
    }
}
