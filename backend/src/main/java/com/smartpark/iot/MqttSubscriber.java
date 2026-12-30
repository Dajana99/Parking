package com.smartpark.iot;

import com.fasterxml.jackson.core.JsonProcessingException;
import com.fasterxml.jackson.databind.ObjectMapper;
import jakarta.annotation.PreDestroy;
import org.eclipse.paho.client.mqttv3.IMqttDeliveryToken;
import org.eclipse.paho.client.mqttv3.MqttCallbackExtended;
import org.eclipse.paho.client.mqttv3.MqttClient;
import org.eclipse.paho.client.mqttv3.MqttConnectOptions;
import org.eclipse.paho.client.mqttv3.MqttException;
import org.eclipse.paho.client.mqttv3.MqttMessage;
import org.eclipse.paho.client.mqttv3.persist.MemoryPersistence;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.boot.autoconfigure.condition.ConditionalOnProperty;
import org.springframework.boot.context.event.ApplicationReadyEvent;
import org.springframework.context.event.EventListener;
import org.springframework.stereotype.Component;

import java.nio.charset.StandardCharsets;
import java.util.concurrent.Executors;
import java.util.concurrent.ScheduledExecutorService;
import java.util.concurrent.TimeUnit;

/**
 * Prijava na MQTT broker i prijem poruka senzora i brojaca:
 * smartpark/{lotId}/spots/{spotId}/occupancy i smartpark/{lotId}/counters/{counterId}/events
 *
 * Ako broker nije dostupan pri pokretanju, backend radi normalno i pokusava ponovo.
 * Posle prekida veze Paho se sam ponovo povezuje, a pretplata se obnavlja u connectComplete.
 * Iskljucuje se sa smartpark.mqtt.enabled=false (npr. u testovima).
 */
@Component
@ConditionalOnProperty(name = "smartpark.mqtt.enabled", havingValue = "true")
public class MqttSubscriber implements MqttCallbackExtended {

    static final String OCCUPANCY_TOPIC = "smartpark/+/spots/+/occupancy";
    static final String COUNTER_TOPIC = "smartpark/+/counters/+/events";
    private static final String[] TOPICS = {OCCUPANCY_TOPIC, COUNTER_TOPIC};

    private static final Logger log = LoggerFactory.getLogger(MqttSubscriber.class);

    private final SensorReadingService readingService;
    private final CounterService counterService;
    private final ObjectMapper objectMapper;
    private final String brokerUrl;
    private final String clientId;
    private final String username;
    private final String password;
    private final int qos;
    private final long retryIntervalMs;
    private final ScheduledExecutorService retry = Executors.newSingleThreadScheduledExecutor(r -> {
        Thread t = new Thread(r, "mqtt-connect");
        t.setDaemon(true);
        return t;
    });

    private MqttClient client;

    public MqttSubscriber(SensorReadingService readingService,
                          CounterService counterService,
                          ObjectMapper objectMapper,
                          @Value("${smartpark.mqtt.broker-url}") String brokerUrl,
                          @Value("${smartpark.mqtt.client-id}") String clientId,
                          @Value("${smartpark.mqtt.username:}") String username,
                          @Value("${smartpark.mqtt.password:}") String password,
                          @Value("${smartpark.mqtt.qos:1}") int qos,
                          @Value("${smartpark.mqtt.retry-interval-ms:10000}") long retryIntervalMs) {
        this.readingService = readingService;
        this.counterService = counterService;
        this.objectMapper = objectMapper;
        this.brokerUrl = brokerUrl;
        this.clientId = clientId;
        this.username = username;
        this.password = password;
        this.qos = qos;
        this.retryIntervalMs = retryIntervalMs;
    }

    @EventListener(ApplicationReadyEvent.class)
    public void start() {
        retry.execute(this::connect);
    }

    private void connect() {
        try {
            if (client == null) {
                client = new MqttClient(brokerUrl, clientId, new MemoryPersistence());
                client.setCallback(this);
            }
            MqttConnectOptions options = new MqttConnectOptions();
            options.setAutomaticReconnect(true);
            options.setCleanSession(true);
            options.setConnectionTimeout(10);
            if (!username.isBlank()) {
                options.setUserName(username);
                options.setPassword(password.toCharArray());
            }
            client.connect(options);
        } catch (MqttException e) {
            log.warn("MQTT broker {} nije dostupan ({}); novi pokusaj za {} s",
                    brokerUrl, e.getMessage(), retryIntervalMs / 1000);
            retry.schedule(this::connect, retryIntervalMs, TimeUnit.MILLISECONDS);
        }
    }

    /** Poziva se posle prvog povezivanja i posle svakog ponovnog - tada se (ponovo) pretplacujemo. */
    @Override
    public void connectComplete(boolean reconnect, String serverUri) {
        try {
            client.subscribe(TOPICS, new int[]{qos, qos});
            log.info("MQTT {} na {}, pretplata na {}", reconnect ? "ponovo povezan" : "povezan",
                    serverUri, String.join(", ", TOPICS));
        } catch (MqttException e) {
            log.error("Pretplata na {} nije uspela", String.join(", ", TOPICS), e);
        }
    }

    @Override
    public void connectionLost(Throwable cause) {
        log.warn("Veza sa MQTT brokerom je prekinuta: {}", cause == null ? "?" : cause.getMessage());
    }

    /**
     * Izuzetak odavde bi Paho shvatio kao gresku i prekinuo vezu, zato se ovde sve hvata:
     * losa poruka se samo belezi u log i preskace.
     */
    @Override
    public void messageArrived(String topic, MqttMessage message) {
        String payload = new String(message.getPayload(), StandardCharsets.UTF_8);
        try {
            String[] parts = topic.split("/");
            if (parts.length == 5 && "spots".equals(parts[2]) && "occupancy".equals(parts[4])) {
                long lotId = Long.parseLong(parts[1]);
                long spotId = Long.parseLong(parts[3]);
                OccupancyMessage msg = objectMapper.readValue(payload, OccupancyMessage.class);
                readingService.handleOccupancy(lotId, spotId, msg);
            } else if (parts.length == 5 && "counters".equals(parts[2]) && "events".equals(parts[4])) {
                long lotId = Long.parseLong(parts[1]);
                CounterMessage msg = objectMapper.readValue(payload, CounterMessage.class);
                counterService.handleEvent(lotId, parts[3], msg);
            } else {
                log.warn("Nepoznata MQTT tema {}", topic);
            }
        } catch (IotMessageRejectedException e) {
            log.warn("Odbijena poruka na {}: {}", topic, e.getMessage());
        } catch (NumberFormatException e) {
            log.warn("Neispravan lotId/spotId u temi {}", topic);
        } catch (JsonProcessingException e) {
            log.warn("Poruka na {} nije ispravan JSON: {}", topic, payload);
        } catch (Exception e) {
            log.error("Greska pri obradi poruke na {}: {}", topic, payload, e);
        }
    }

    @Override
    public void deliveryComplete(IMqttDeliveryToken token) {
        // backend samo prima poruke
    }

    @PreDestroy
    public void stop() {
        retry.shutdownNow();
        if (client != null) {
            try {
                if (client.isConnected()) {
                    client.disconnect();
                }
                client.close();
            } catch (MqttException e) {
                log.debug("Zatvaranje MQTT klijenta: {}", e.getMessage());
            }
        }
    }
}
