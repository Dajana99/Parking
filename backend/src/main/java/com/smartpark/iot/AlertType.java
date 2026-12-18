package com.smartpark.iot;

/** Vrste upozorenja za operatera (pravila za anomalije, faze A-C). */
public enum AlertType {
    /** Senzor javlja zauzeto mesto, a na njemu nema rezervacije u vremenskom prozoru. */
    ZAUZETO_BEZ_REZERVACIJE,
    /** Senzor nije poslao ni ocitavanje ni heartbeat duze od dozvoljenog. */
    SENZOR_CUTI,
    /** Senzor u kratkom roku vise puta menja zauzeto/slobodno. */
    TREPERENJE,
    /** Broj vozila po brojacu ne odgovara broju zauzetih mesta po senzorima. */
    NESLAGANJE_BROJACA,
    /** Poruka sa neispravnim potpisom, starim rednim brojem ili vremenom. */
    LAZNA_PORUKA
}
