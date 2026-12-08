package panel

import (
	"context"
	"crypto/rand"
	"errors"

	"golang.org/x/crypto/bcrypt"

	"github.com/Link2theWorld/mintyx/internal/model"
	"github.com/Link2theWorld/mintyx/internal/store"
)

// ErrNoAdmin means the panel has not been set up yet, so there is no password to reset.
var ErrNoAdmin = errors.New("the panel has no admin account yet; open the panel to create one")

// ResetAdminPassword gives the admin account a new random password and returns the account
// name and that password. It backs `mintyx reset-password`, run on the server by someone who
// lost the old password: whoever can open the database there controls the panel anyway.
// Sessions opened with the old password stop working, also in a panel process that is
// already running against the same database (see credTag).
func ResetAdminPassword(ctx context.Context, st *store.Store) (user, password string, err error) {
	user, password, _, err = resetAdminPassword(ctx, st, false)
	return user, password, err
}

// ResetAdminPasswordRemovingLoginKeys is ResetAdminPassword that also removes every login key,
// for `mintyx reset-password -remove-login-keys` when a device that held one is lost. Both
// change in one transaction, so neither happens alone, and no key can be added between them.
// It reports how many keys there were.
func ResetAdminPasswordRemovingLoginKeys(ctx context.Context, st *store.Store) (user, password string, removed int64, err error) {
	return resetAdminPassword(ctx, st, true)
}

func resetAdminPassword(ctx context.Context, st *store.Store, removeKeys bool) (user, password string, removed int64, err error) {
	if _, found, err := st.GetSetting(ctx, settingAdminHash); err != nil {
		return "", "", 0, err
	} else if !found {
		return "", "", 0, ErrNoAdmin
	}
	if user, _, err = st.GetSetting(ctx, settingAdminUser); err != nil {
		return "", "", 0, err
	}
	// 26 base32 characters: 130 random bits, well inside the 10-character and 72-byte limits.
	// Hashed before anything is written, so the slow part sits outside the transaction.
	password = rand.Text()
	hash, err := bcrypt.GenerateFromPassword([]byte(password), bcrypt.DefaultCost)
	if err != nil {
		return "", "", 0, err
	}
	if removeKeys {
		removed, err = st.DeleteLoginKeysAndSetSetting(ctx, settingAdminHash, string(hash))
	} else {
		err = st.SetSetting(ctx, settingAdminHash, string(hash))
	}
	if err != nil {
		return "", "", 0, err
	}
	// Best effort, as for every other action: failing here must not withhold a password that
	// is already in force.
	if removed > 0 {
		_ = st.AppendAudit(ctx, &model.AuditEntry{Action: "loginkey.revoke", Target: "all", Detail: "reset-password"})
	}
	_ = st.AppendAudit(ctx, &model.AuditEntry{Action: "password.reset", Target: user})
	return user, password, removed, nil
}

// TOTPEnabled says whether the admin signs in with a two-step code as well as the password.
func TOTPEnabled(ctx context.Context, st *store.Store) (bool, error) {
	v, _, err := st.GetSetting(ctx, settingTOTPSecret)
	return v != "", err
}

// DisableTOTP turns two-step sign-in off, for `mintyx reset-password -disable-totp` when the
// phone with the authenticator app is gone. It reports whether it was on.
func DisableTOTP(ctx context.Context, st *store.Store) (bool, error) {
	on, err := TOTPEnabled(ctx, st)
	if err != nil || !on {
		return false, err
	}
	if err := disableTOTP(ctx, st); err != nil {
		return false, err
	}
	user, _, _ := st.GetSetting(ctx, settingAdminUser)
	_ = st.AppendAudit(ctx, &model.AuditEntry{Action: "totp.disable", Target: user, Detail: "reset-password"})
	return true, nil
}

func disableTOTP(ctx context.Context, st *store.Store) error {
	return st.SetSettings(ctx, map[string]string{settingTOTPSecret: "", settingTOTPStep: ""})
}
