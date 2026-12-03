package com.smartpark.user;

import com.smartpark.auth.dto.UserResponse;
import com.smartpark.security.AuthenticatedUser;
import com.smartpark.user.dto.ChangeRoleRequest;
import io.swagger.v3.oas.annotations.Operation;
import io.swagger.v3.oas.annotations.tags.Tag;
import jakarta.validation.Valid;
import org.springframework.security.access.prepost.PreAuthorize;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.*;

import java.util.List;

@RestController
@RequestMapping("/api/users")
@PreAuthorize("hasRole('ADMINISTRATOR')")
@Tag(name = "Nalozi (administrator)")
public class UserAdminController {

    private final UserAdminService userAdminService;

    public UserAdminController(UserAdminService userAdminService) {
        this.userAdminService = userAdminService;
    }

    @GetMapping
    @Operation(summary = "Spisak naloga", description = "Opcioni filter ?role=OPERATER")
    public List<UserResponse> list(@RequestParam(required = false) RoleName role) {
        return userAdminService.list(role);
    }

    /** FR-05 */
    @PutMapping("/{id}/role")
    @Operation(summary = "Promena uloge", description = "409 za sopstveni nalog")
    public UserResponse changeRole(@AuthenticationPrincipal AuthenticatedUser me,
                                   @PathVariable Long id,
                                   @Valid @RequestBody ChangeRoleRequest req) {
        return userAdminService.changeRole(me.id(), id, req.role());
    }
}
