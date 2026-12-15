//go:build windows

package config

import (
	"strings"
	"testing"

	"golang.org/x/sys/windows"
)

// The file's ACL has one entry, for the current user, and inherits nothing.
func assertOwnerOnly(t *testing.T, path string) {
	t.Helper()
	sd, err := windows.GetNamedSecurityInfo(path, windows.SE_FILE_OBJECT, windows.DACL_SECURITY_INFORMATION)
	if err != nil {
		t.Fatal(err)
	}
	user, err := windows.GetCurrentProcessToken().GetTokenUser()
	if err != nil {
		t.Fatal(err)
	}
	sddl := sd.String()
	// "D:P" or "D:PAI": protected (no inherited entries), one ACE.
	ace := "(A;;FA;;;" + user.User.Sid.String() + ")"
	if !strings.HasPrefix(sddl, "D:P") || !strings.HasSuffix(sddl, ace) || strings.Count(sddl, "(") != 1 {
		t.Fatalf("DACL = %s, want only %s", sddl, ace)
	}
	if strings.Contains(sddl, "BU") || strings.Contains(sddl, "WD") {
		t.Fatal("other users have access")
	}
}
