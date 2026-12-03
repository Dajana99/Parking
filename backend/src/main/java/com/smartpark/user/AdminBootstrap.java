package com.smartpark.user;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.boot.ApplicationArguments;
import org.springframework.boot.ApplicationRunner;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.stereotype.Component;
import org.springframework.transaction.annotation.Transactional;

import java.util.Locale;

/**
 * Registracija uvek pravi vozaca, pa prvi administrator nastaje ovde: ako su u .env postavljeni
 * ADMIN_EMAIL i ADMIN_PASSWORD, a nalog sa tim e-mailom ne postoji, pravi se pri pokretanju.
 * Lozinka se cita iz okruzenja (spec. 8.1) i odmah hesira; ne loguje se.
 */
@Component
public class AdminBootstrap implements ApplicationRunner {

    private static final Logger log = LoggerFactory.getLogger(AdminBootstrap.class);

    private final UserRepository userRepository;
    private final RoleRepository roleRepository;
    private final PasswordEncoder passwordEncoder;
    private final String email;
    private final String password;
    private final String name;

    public AdminBootstrap(UserRepository userRepository,
                          RoleRepository roleRepository,
                          PasswordEncoder passwordEncoder,
                          @Value("${smartpark.admin.email:}") String email,
                          @Value("${smartpark.admin.password:}") String password,
                          @Value("${smartpark.admin.name:Administrator}") String name) {
        this.userRepository = userRepository;
        this.roleRepository = roleRepository;
        this.passwordEncoder = passwordEncoder;
        this.email = email;
        this.password = password;
        this.name = name;
    }

    @Override
    @Transactional
    public void run(ApplicationArguments args) {
        if (email == null || email.isBlank() || password == null || password.isBlank()) {
            return;
        }
        String normalized = email.trim().toLowerCase(Locale.ROOT);
        if (userRepository.existsByEmail(normalized)) {
            return;
        }
        if (password.length() < 8) {
            log.warn("ADMIN_PASSWORD je kraca od 8 karaktera - administrator nije napravljen");
            return;
        }
        Role admin = roleRepository.findByName(RoleName.ADMINISTRATOR)
                .orElseThrow(() -> new IllegalStateException("Uloga ADMINISTRATOR ne postoji u bazi."));
        userRepository.save(new User(name.trim(), normalized, passwordEncoder.encode(password), admin));
        log.info("Napravljen pocetni administrator {}", normalized);
    }
}
