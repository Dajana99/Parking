package com.smartpark.security;

import com.smartpark.ApiIntegrationTestSupport;
import org.junit.jupiter.api.Test;

import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

/** Integracioni test (spec. 8.3): zabrana pristupa pogresnoj ulozi (403) i promena uloge (FR-03, FR-05). */
class RoleAccessIntegrationTest extends ApiIntegrationTestSupport {

    private static final String LOT_JSON = """
            {"name":"Nova lokacija","address":"Ulica 1","capacity":10}
            """;

    @Test
    void bezTokenaJe401() throws Exception {
        mvc.perform(get("/api/lots")).andExpect(status().isUnauthorized());
        mvc.perform(get("/api/sessions/my")).andExpect(status().isUnauthorized());
    }

    @Test
    void vozacNemaPristupAdministratorskimIOperaterskimFunkcijama() throws Exception {
        TestUser driver = register();

        postAs(driver, "/api/lots", LOT_JSON).andExpect(status().isForbidden());
        getAs(driver, "/api/users").andExpect(status().isForbidden());
        getAs(driver, "/api/sessions").andExpect(status().isForbidden());
        getAs(driver, "/api/penalties").andExpect(status().isForbidden());
        postAs(driver, "/api/penalties/1/void", "{\"reason\":\"test\"}").andExpect(status().isForbidden());
        postAs(driver, "/api/subscription-plans",
                "{\"lotId\":1,\"name\":\"X\",\"durationDays\":30,\"price\":100}")
                .andExpect(status().isForbidden());
    }

    @Test
    void operaterNeMozeDaMenjaLokacijeNiNaloge() throws Exception {
        TestUser operator = registerAs("OPERATER");

        getAs(operator, "/api/sessions").andExpect(status().isOk());
        postAs(operator, "/api/lots", LOT_JSON).andExpect(status().isForbidden());
        getAs(operator, "/api/users").andExpect(status().isForbidden());
        getAs(operator, "/api/reservations/my").andExpect(status().isForbidden());
    }

    @Test
    void administratorMenjaUloguKojaVaziOdmah() throws Exception {
        TestUser admin = registerAs("ADMINISTRATOR");
        TestUser driver = register();

        getAs(admin, "/api/users?role=VOZAC").andExpect(status().isOk());
        getAs(driver, "/api/sessions").andExpect(status().isForbidden());

        perform(admin, put("/api/users/" + driver.id() + "/role"), "{\"role\":\"OPERATER\"}")
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.role").value("OPERATER"));

        // isti token, nova uloga
        getAs(driver, "/api/sessions").andExpect(status().isOk());

        // administrator ne menja sopstvenu ulogu
        perform(admin, put("/api/users/" + admin.id() + "/role"), "{\"role\":\"VOZAC\"}")
                .andExpect(status().isConflict());
    }
}
