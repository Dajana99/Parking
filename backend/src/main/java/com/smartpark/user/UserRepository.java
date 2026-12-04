package com.smartpark.user;

import org.springframework.data.jpa.repository.JpaRepository;

import java.util.List;
import java.util.Optional;

public interface UserRepository extends JpaRepository<User, Long> {

    Optional<User> findByEmail(String email);

    boolean existsByEmail(String email);

    /** FR-05: spisak naloga za administratora. */
    List<User> findAllByOrderByIdAsc();

    List<User> findByRole_NameOrderByIdAsc(RoleName name);

    long countByRole_Name(RoleName name);
}
