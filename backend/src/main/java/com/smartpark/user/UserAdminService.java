package com.smartpark.user;

import com.smartpark.auth.dto.UserResponse;
import com.smartpark.common.exception.ConflictException;
import com.smartpark.common.exception.NotFoundException;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.util.List;

/** FR-05: administrator upravlja nalozima i ulogama drugih korisnika. */
@Service
public class UserAdminService {

    private final UserRepository userRepository;
    private final RoleRepository roleRepository;

    public UserAdminService(UserRepository userRepository, RoleRepository roleRepository) {
        this.userRepository = userRepository;
        this.roleRepository = roleRepository;
    }

    @Transactional(readOnly = true)
    public List<UserResponse> list(RoleName role) {
        List<User> users = role == null
                ? userRepository.findAllByOrderByIdAsc()
                : userRepository.findByRole_NameOrderByIdAsc(role);
        return users.stream().map(UserResponse::from).toList();
    }

    /** Uloga vazi odmah: JWT filter ucitava korisnika iz baze pri svakom zahtevu. */
    @Transactional
    public UserResponse changeRole(Long adminId, Long userId, RoleName newRole) {
        if (adminId.equals(userId)) {
            throw new ConflictException("Ne mozete menjati sopstvenu ulogu.");
        }
        User user = userRepository.findById(userId)
                .orElseThrow(() -> new NotFoundException("Korisnik " + userId + " ne postoji."));
        Role role = roleRepository.findByName(newRole)
                .orElseThrow(() -> new IllegalStateException("Uloga " + newRole + " ne postoji u bazi."));
        user.setRole(role);
        return UserResponse.from(user);
    }
}
