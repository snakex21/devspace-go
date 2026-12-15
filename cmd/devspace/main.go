package main

import (
	"encoding/json"
	"fmt"
	"os"
	"path/filepath"
	"strings"

	"github.com/snakex21/devspace-go/internal/config"
	"github.com/snakex21/devspace-go/internal/locales"
	"github.com/snakex21/devspace-go/internal/server"
	"github.com/snakex21/devspace-go/internal/workspace"
)

func main() {
	// Parse CLI arguments. Run-time flags (--verbose, --no-tunnel) may come
	// alone or after serve/start.
	args, flags := splitRunFlags(os.Args[1:])
	if flags.verbose {
		os.Setenv("DEVSPACE_TUNNEL_VERBOSE", "1")
	}
	if flags.tunnel != "" {
		os.Setenv("DEVSPACE_TUNNEL", flags.tunnel)
	}
	if len(args) > 0 {
		switch args[0] {
		case "serve", "start":
			runServer()
		case "init":
			runInit()
		case "doctor":
			runDoctor()
		case "config":
			if len(args) > 1 && args[1] == "get" {
				runConfigShow()
			} else {
				fmt.Println("Usage: devspace config get")
			}
		case "help", "--help", "-h":
			printHelp()
		default:
			fmt.Printf("Unknown command: %s\n", args[0])
			fmt.Println("Run 'devspace help' for usage.")
		}
		return
	}

	// Default: check config, suggest GUI if missing, otherwise run server
	cfg := config.LoadConfig()

	if len(cfg.AllowedRoots) == 0 {
		fmt.Fprintln(os.Stderr, "Error: Dev Space Go nie jest skonfigurowany.")
		fmt.Fprintln(os.Stderr, "Uruchom konfigurator: devspace-gui.exe")
		fmt.Fprintln(os.Stderr, "Lub tekstowo:         devspace.exe init")
		os.Exit(1)
	}
	runServerWithConfig(cfg)
}

func runServer() {
	cfg := config.LoadConfig()

	if len(cfg.AllowedRoots) == 0 {
		fmt.Fprintln(os.Stderr, "Error: DEVSPACE_ALLOWED_ROOTS must be set.")
		fmt.Fprintln(os.Stderr, "Run 'devspace init' to configure.")
		os.Exit(1)
	}

	runServerWithConfig(cfg)
}

func runServerWithConfig(cfg *config.Config) {
	for _, warning := range append(cfg.Warnings, cfg.Problems()...) {
		fmt.Fprintf(os.Stderr, "Warning: %s\n", warning)
	}

	// Initialize locale system
	locales.Init(cfg.Lang)
	if cfg.Lang == "" {
		locales.Init("pl")
	}

	srv, err := server.New(cfg)
	if err != nil {
		fmt.Fprintf(os.Stderr, "Failed to create server: %v\n", err)
		os.Exit(1)
	}

	if err := srv.Start(); err != nil {
		fmt.Fprintf(os.Stderr, "Server error: %v\n", err)
		os.Exit(1)
	}
}

func runInit() {
	fmt.Println("Dev Space Go Init")
	fmt.Println("=============")
	fmt.Println()

	cfg := config.DefaultConfig()

	// Read roots
	fmt.Print("Allowed roots (comma-separated paths): ")
	var rootsInput string
	fmt.Scanln(&rootsInput)
	if rootsInput != "" {
		cfg.AllowedRoots = splitAndTrim(rootsInput, ",")
	} else {
		home, _ := os.UserHomeDir()
		cfg.AllowedRoots = []string{home}
		fmt.Printf("Defaulting to: %s\n", home)
	}

	// Read port
	fmt.Printf("Port [%d]: ", cfg.Port)
	var portInput int
	fmt.Scanf("%d", &portInput)
	if portInput > 0 {
		cfg.Port = portInput
	}

	// Read public URL
	fmt.Printf("Public base URL [%s]: ", cfg.PublicBaseURL)
	var urlInput string
	fmt.Scanln(&urlInput)
	if urlInput != "" {
		cfg.PublicBaseURL = urlInput
	}

	// Save config
	if err := saveConfig(cfg); err != nil {
		fmt.Fprintf(os.Stderr, "Failed to save config: %v\n", err)
		os.Exit(1)
	}

	fmt.Println()
	fmt.Println("Configuration saved!")
	fmt.Printf("  Config: %s\n", cfg.ConfigDir)
	fmt.Println()
	fmt.Println("Run 'devspace serve' to start the server.")
}

func runDoctor() {
	fmt.Println("Dev Space Go Doctor")
	fmt.Println("=====================")
	fmt.Println()

	// Check Go version
	fmt.Println("[ok] Go runtime")

	// Check config
	cfg := config.LoadConfig()
	for _, warning := range append(cfg.Warnings, cfg.Problems()...) {
		fmt.Printf("[!] %s\n", warning)
	}
	if len(cfg.AllowedRoots) > 0 {
		fmt.Printf("[ok] Allowed roots: %s\n", strings.Join(cfg.AllowedRoots, ", "))
	} else {
		fmt.Println("[!] No allowed roots configured")
	}

	// Extra roots outside the workspace
	policy, problems := workspace.NewAccessPolicy(cfg)
	for _, problem := range problems {
		fmt.Printf("[!] %s\n", problem)
	}
	switch policy.Mode() {
	case config.AccessModeFull:
		where := "locally and through the public tunnel"
		if !cfg.OutsideAccess.RemoteEnabled() {
			where = "locally only; tunnel requests stay confined to the workspace"
		}
		fmt.Printf("[!] Full disk access outside the workspace (outsideAccess.mode: full), %s\n", where)
		if cfg.OutsideAccess.DenyDefaultsEnabled() {
			fmt.Println("[ok] Built-in deny list active (SSH private keys, credential stores, browser passwords/cookies, gh tokens, Dev Space Go config/state)")
		} else {
			fmt.Println("[!] Built-in deny list disabled (outsideAccess.denyDefaults: false)")
		}
		for _, entry := range cfg.OutsideAccess.Deny {
			fmt.Printf("[ok] Custom deny entry: %s\n", entry)
		}
	case config.AccessModeOff:
		fmt.Println("[ok] Tools are confined to the workspace (outsideAccess.mode: off)")
	}
	for _, root := range policy.Roots(workspace.OriginLocal) {
		access := "read-only"
		if root.Writable {
			access = "read-write"
		}
		fmt.Printf("[ok] Extra root (%s): %s\n", access, root.Path)
	}
	if len(policy.Roots(workspace.OriginLocal)) > 0 {
		if cfg.OutsideAccess.RemoteEnabled() {
			fmt.Println("[!] Extra roots are also available through the public tunnel (disable with outsideAccess.remote: false or the GUI checkbox)")
		} else {
			fmt.Println("[ok] Extra roots are local-only; tunnel requests stay confined to the workspace")
		}
	}

	// Check shell availability
	fmt.Println("[ok] Shell available (PowerShell on Windows, bash on Unix)")

	// Check state directory
	if _, err := os.Stat(cfg.StateDir); os.IsNotExist(err) {
		fmt.Printf("[ok] State directory will be created: %s\n", cfg.StateDir)
	} else {
		fmt.Printf("[ok] State directory exists: %s\n", cfg.StateDir)
	}

	fmt.Println()
	fmt.Println("Ready to serve!")
}

func runConfigShow() {
	cfg := config.LoadConfig()

	fmt.Println("Dev Space Go Configuration")
	fmt.Println("===========================")
	fmt.Printf("Host:            %s\n", cfg.Host)
	fmt.Printf("Port:            %d\n", cfg.Port)
	fmt.Printf("Public URL:      %s\n", cfg.PublicBaseURL)
	fmt.Printf("Allowed Roots:   %s\n", strings.Join(cfg.AllowedRoots, ", "))
	fmt.Printf("State Dir:       %s\n", cfg.StateDir)
	fmt.Printf("Config Dir:      %s\n", cfg.ConfigDir)
	fmt.Printf("Agent Dir:       %s\n", cfg.AgentDir)
	fmt.Printf("Tool Mode:       %s\n", cfg.ToolMode)
	fmt.Printf("Tool Naming:     %s\n", cfg.ToolNaming)
	fmt.Printf("Shell:           %s\n", cfg.Shell)
	fmt.Printf("Język:           %s\n", cfg.Lang)
	fmt.Printf("Widgets:         %s\n", cfg.Widgets)
	fmt.Printf("Skills:          %v\n", cfg.SkillsEnabled)
	fmt.Printf("Log Level:       %s\n", cfg.Logging.Level)
	fmt.Printf("Log Format:      %s\n", cfg.Logging.Format)
}

func printHelp() {
	fmt.Print(`Dev Space Go — Web MCP Coding Workspace (Go)

Usage:
  devspace [command]

Commands:
  serve       Start the MCP server (default)
              --verbose    also show the raw cloudflared/ssh output
                           (always saved in <stateDir>/logs/devspace.log)
              --no-tunnel  local only, no public URL
              --ngrok      use only ngrok (your own ngrok.exe and authtoken)
              --pinggy     use only pinggy (skip cloudflared)
              --quick      use only a cloudflared quick tunnel
              --permanent  use only the permanent address (set in the GUI)
  init        Text-based interactive configuration
  doctor      Diagnostic checks
  config get  Show current configuration
  help        Show this help

GUI Configurator:
  devspace-gui.exe    Desktop configuration window

Environment:
  DEVSPACE_ALLOWED_ROOTS       Required. Comma-separated allowed paths.
  DEVSPACE_PUBLIC_BASE_URL     Public base URL (default: http://127.0.0.1:7676)
  HOST                         Listen host (default: 127.0.0.1)
  PORT                         Listen port (default: 7676)
  DEVSPACE_TUNNEL              auto (default), permanent, ngrok, quick, pinggy or off
  DEVSPACE_NGROK_DOMAIN        your ngrok static domain (turns ngrok on in auto)
  DEVSPACE_TUNNEL_VERBOSE      1 = show raw tunnel program output
`)
}

// helpers

type runFlags struct {
	verbose bool
	// tunnel is the DEVSPACE_TUNNEL value a flag asks for ("" = auto).
	tunnel string
}

func splitRunFlags(all []string) ([]string, runFlags) {
	var flags runFlags
	args := make([]string, 0, len(all))
	for _, arg := range all {
		switch arg {
		case "--verbose", "-v":
			flags.verbose = true
		case "--no-tunnel":
			flags.tunnel = "off"
		case "--ngrok":
			flags.tunnel = "ngrok"
		case "--pinggy":
			flags.tunnel = "pinggy"
		case "--quick":
			flags.tunnel = "quick"
		case "--permanent":
			flags.tunnel = "named"
		default:
			args = append(args, arg)
		}
	}
	return args, flags
}

func splitAndTrim(s, sep string) []string {
	parts := strings.Split(s, sep)
	var result []string
	for _, p := range parts {
		if trimmed := strings.TrimSpace(p); trimmed != "" {
			result = append(result, trimmed)
		}
	}
	return result
}

func saveConfig(cfg *config.Config) error {
	if err := os.MkdirAll(cfg.ConfigDir, 0700); err != nil {
		return fmt.Errorf("create config dir: %w", err)
	}

	configPath := filepath.Join(cfg.ConfigDir, "config.json")
	portableCfg := *cfg
	portableCfg.StateDir = config.PortablePath(cfg.StateDir)
	portableCfg.WorktreeRoot = config.PortablePath(cfg.WorktreeRoot)
	portableCfg.AgentDir = config.PortablePath(cfg.AgentDir)
	portableCfg.ConfigDir = config.PortablePath(cfg.ConfigDir)
	data, err := json.MarshalIndent(&portableCfg, "", "  ")
	if err != nil {
		return fmt.Errorf("marshal config: %w", err)
	}

	if err := config.WriteFileAtomic(configPath, data, 0600); err != nil {
		return fmt.Errorf("write config: %w", err)
	}

	fmt.Printf("Configuration saved to %s\n", cfg.ConfigDir)
	return nil
}
