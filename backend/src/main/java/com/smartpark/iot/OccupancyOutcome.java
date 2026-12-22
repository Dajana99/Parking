package com.smartpark.iot;

/** Sta je ocitavanje senzora promenilo u poslovnom procesu (za log i testove). */
public enum OccupancyOutcome {
    /** Vozilo je stiglo na rezervisano mesto - parkiranje je zapoceto (POTVRDJENA -> AKTIVNA). */
    PARKIRANJE_ZAPOCETO,
    /** Vozilo je otislo sa mesta - parkiranje je zavrseno i obracunato. */
    PARKIRANJE_ZAVRSENO,
    /** Mesto je zauzeto bez rezervacije - napravljeno je upozorenje. */
    ZAUZETO_BEZ_REZERVACIJE,
    /** Vozilo bez rezervacije je otislo - mesto je ponovo slobodno (ili rezervisano). */
    MESTO_OSLOBODJENO,
    /** Ocitavanje potvrdjuje postojece stanje ili je mesto van upotrebe. */
    BEZ_PROMENE
}
