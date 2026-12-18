package com.smartpark.iot;

/** Vrsta zabelezene poruke uredjaja. */
public enum ReadingKind {
    /** Senzor: mesto je zauzeto ili slobodno (polje occupied). */
    ZAUZETOST,
    /** Senzor: "ziv sam", bez promene stanja. */
    HEARTBEAT,
    /** Brojac: vozilo je uslo na lokaciju (ENTRY). */
    ULAZ,
    /** Brojac: vozilo je izaslo sa lokacije (EXIT). */
    IZLAZ
}
