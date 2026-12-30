package com.smartpark.iot.dto;

import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Size;

public record CloseAlertRequest(
        @NotBlank(message = "Napomena je obavezna")
        @Size(max = 500, message = "Napomena moze imati najvise 500 karaktera") String note) {
}
