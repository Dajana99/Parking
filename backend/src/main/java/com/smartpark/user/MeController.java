package com.smartpark.user;

import com.smartpark.auth.dto.UserResponse;
import com.smartpark.common.ApiException;
import com.smartpark.security.AuthenticatedUser;
import com.smartpark.user.dto.DeleteAccountRequest;
import com.smartpark.user.dto.UpdateProfileRequest;
import io.swagger.v3.oas.annotations.Operation;
import io.swagger.v3.oas.annotations.tags.Tag;
import jakarta.validation.Valid;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.*;

/** Podaci o prijavljenom korisniku, izmena profila i brisanje naloga (FR-04). */
@RestController
@RequestMapping("/api/me")
@Tag(name = "Moj nalog")
public class MeController {

    private final UserRepository userRepository;
    private final AccountService accountService;

    public MeController(UserRepository userRepository, AccountService accountService) {
        this.userRepository = userRepository;
        this.accountService = accountService;
    }

    @GetMapping
    @Operation(summary = "Ko sam ja", description = "Vraca prijavljenog korisnika; 401 bez tokena")
    public UserResponse me(@AuthenticationPrincipal AuthenticatedUser me) {
        return userRepository.findById(me.id())
                .map(UserResponse::from)
                .orElseThrow(() -> new ApiException(HttpStatus.UNAUTHORIZED, "Nalog vise ne postoji."));
    }

    @PutMapping
    @Operation(summary = "Izmena profila", description = "Ime i (opciono) lozinka; 400 pogresna trenutna lozinka")
    public UserResponse update(@AuthenticationPrincipal AuthenticatedUser me,
                               @Valid @RequestBody UpdateProfileRequest req) {
        return accountService.updateProfile(me.id(), req);
    }

    /** DELETE sa telom: {"password": "..."} */
    @DeleteMapping
    @Operation(summary = "Brisanje sopstvenog naloga",
            description = "204; 400 pogresna lozinka; 409 parkiranje u toku ili neplacena kazna")
    public ResponseEntity<Void> delete(@AuthenticationPrincipal AuthenticatedUser me,
                                       @Valid @RequestBody DeleteAccountRequest req) {
        accountService.deleteOwnAccount(me.id(), req.password());
        return ResponseEntity.noContent().build();
    }
}
