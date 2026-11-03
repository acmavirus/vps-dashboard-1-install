package main

import (
	"bufio"
	"encoding/json"
	"fmt"
	"log"
	stdnet "net"
	"os"
	"os/exec"
	"path/filepath"
	"regexp"
	"runtime"
	"strings"
	"sync"
	"time"

	"github.com/gin-gonic/gin"
)

var ruleRegex = regexp.MustCompile(`^\[\s*(\d+)\]\s+(.*?)\s+(ALLOW IN|DENY IN|ALLOW OUT|DENY OUT|ALLOW|DENY)\s+(.*)$`)

var (
	spamAlertsMutex  sync.RWMutex
	ActiveSpamAlerts = []SpamAlert{}
)

func registerSecurityRoutes(api *gin.RouterGroup) {
	api.GET("/security/settings", func(c *gin.Context) {
		c.JSON(200, loadSecuritySettings())
	})

	api.POST("/security/settings", func(c *gin.Context) {
		var settings SecuritySettings
		if err := c.BindJSON(&settings); err != nil {
			c.JSON(400, gin.H{"error": "Invalid request"})
			return
		}
		if settings.BanThreshold <= 0 {
			settings.BanThreshold = 1
		}
		if err := saveSecuritySettings(settings); err != nil {
			c.JSON(500, gin.H{"error": err.Error()})
			return
		}
		c.JSON(200, gin.H{"status": "ok", "settings": settings})
	})

	api.POST("/security/harden-all", func(c *gin.Context) {
		res, err := hardenEntireServer()
		if err != nil {
			c.JSON(500, gin.H{"error": err.Error(), "details": res})
			return
		}
		c.JSON(200, gin.H{"status": "ok", "message": "Đã gia cố bảo mật và cách ly toàn bộ hệ thống thành công", "result": res})
	})

	api.GET("/security/logs", func(c *gin.Context) {
		c.JSON(200, loadSecurityLogs())
	})

	api.POST("/security/clear-logs", func(c *gin.Context) {
		if err := clearSecurityLogsSQL(); err != nil {
			c.JSON(500, gin.H{"error": err.Error()})
			return
		}
		c.JSON(200, gin.H{"status": "ok"})
	})

	api.POST("/security/ban", func(c *gin.Context) {
		var req struct {
			IP     string `json:"ip"`
			Domain string `json:"domain"`
		}
		if err := c.BindJSON(&req); err != nil {
			c.JSON(400, gin.H{"error": "Invalid request"})
			return
		}

		ip := strings.TrimSpace(req.IP)
		domain := strings.TrimSpace(req.Domain)
		if stdnet.ParseIP(ip) == nil {
			c.JSON(400, gin.H{"error": "Invalid IP address"})
			return
		}

		if isPrivateOrLocalIP(ip) {
			c.JSON(400, gin.H{"error": "Cannot ban private or local IP addresses"})
			return
		}

		var cfMsg string
		// Thử ban qua Cloudflare trước nếu được truyền domain hợp lệ
		if domain != "" && domain != "-" && domain != "Default Server" {
			cfBlocked, cfErr := banIPCloudflare(ip, domain)
			if cfErr == nil && cfBlocked {
				cfMsg = " & blocked on Cloudflare"
			} else {
				log.Printf("[Manual Ban] Cloudflare ban failed/not applicable for %s: %v\n", domain, cfErr)
				cfMsg = " & Cloudflare ban failed"
			}
		}

		if runtime.GOOS == "windows" {
			_ = logSecurityEventSQL(SecurityLogEntry{
				IP:        ip,
				Timestamp: time.Now(),
				URI:       "Manual Ban",
				Domain:    domain,
				UserAgent: "-",
				Action:    "Simulation Banned Manually" + cfMsg,
			})
			c.JSON(200, gin.H{"status": "ok", "message": "Simulation: Banned IP " + ip + cfMsg})
			return
		}

		var cmd *exec.Cmd
		if strings.Contains(ip, ":") {
			cmd = exec.Command("ufw", "deny", "from", ip, "to", "any")
		} else {
			cmd = exec.Command("ufw", "insert", "1", "deny", "from", ip, "to", "any")
		}
		output, err := cmd.CombinedOutput()
		if err != nil {
			c.JSON(500, gin.H{"error": err.Error(), "details": string(output)})
			return
		}

		_ = logSecurityEventSQL(SecurityLogEntry{
			IP:        ip,
			Timestamp: time.Now(),
			URI:       "Manual Ban",
			Domain:    domain,
			UserAgent: "-",
			Action:    "Banned Manually" + cfMsg,
		})

		c.JSON(200, gin.H{"status": "ok", "message": strings.TrimSpace(string(output)) + cfMsg})
	})

	api.POST("/security/unban", func(c *gin.Context) {
		var req struct {
			IP string `json:"ip"`
		}
		if err := c.BindJSON(&req); err != nil {
			c.JSON(400, gin.H{"error": "Invalid request"})
			return
		}

		ip := strings.TrimSpace(req.IP)
		if stdnet.ParseIP(ip) == nil {
			c.JSON(400, gin.H{"error": "Invalid IP address"})
			return
		}

		// Gọi gỡ chặn trên Cloudflare song song
		cfUnbannedCount, cfErr := unbanIPCloudflare(ip)
		var cfMsg string
		if cfErr != nil {
			log.Printf("[Manual Unban] Cloudflare unban error: %v\n", cfErr)
			cfMsg = " (Cloudflare unban error)"
		} else if cfUnbannedCount > 0 {
			cfMsg = fmt.Sprintf(" (Removed %d rules from Cloudflare)", cfUnbannedCount)
		}

		if runtime.GOOS == "windows" {
			_ = logSecurityEventSQL(SecurityLogEntry{
				IP:        ip,
				Timestamp: time.Now(),
				URI:       "Manual Unban",
				Domain:    "-",
				UserAgent: "-",
				Action:    "Simulation Unbanned Manually" + cfMsg,
			})
			c.JSON(200, gin.H{"status": "ok", "message": "Simulation: Unbanned IP " + ip + cfMsg})
			return
		}

		cmd := exec.Command("ufw", "delete", "deny", "from", ip)
		output, err := cmd.CombinedOutput()
		if err != nil {
			// Nếu gỡ Cloudflare thành công nhưng UFW lỗi, vẫn có thể báo thành công một phần
			if cfUnbannedCount > 0 {
				c.JSON(200, gin.H{"status": "ok", "message": fmt.Sprintf("Removed %d rules from Cloudflare. UFW error: %s", cfUnbannedCount, strings.TrimSpace(string(output)))})
				return
			}
			c.JSON(500, gin.H{"error": err.Error(), "details": string(output)})
			return
		}

		_ = logSecurityEventSQL(SecurityLogEntry{
			IP:        ip,
			Timestamp: time.Now(),
			URI:       "Manual Unban",
			Domain:    "-",
			UserAgent: "-",
			Action:    "Unbanned Manually" + cfMsg,
		})

		c.JSON(200, gin.H{"status": "ok", "message": strings.TrimSpace(string(output)) + cfMsg})
	})

	api.GET("/security/cloudflare/zones", func(c *gin.Context) {
		zones, err := getCFZones()
		if err != nil {
			c.JSON(500, gin.H{"error": err.Error()})
			return
		}
		c.JSON(200, zones)
	})

	// Firewall Endpoints
	api.GET("/firewall", func(c *gin.Context) {
		c.JSON(200, getFirewallStatus())
	})

	api.POST("/firewall/toggle", func(c *gin.Context) {
		var req struct {
			Enabled bool `json:"enabled"`
		}
		if err := c.BindJSON(&req); err != nil {
			c.JSON(400, gin.H{"error": "Invalid request"})
			return
		}

		var cmd *exec.Cmd
		if req.Enabled {
			cmd = exec.Command("ufw", "--force", "enable")
		} else {
			cmd = exec.Command("ufw", "disable")
		}

		output, err := cmd.CombinedOutput()
		if err != nil {
			c.JSON(500, gin.H{"error": err.Error(), "details": string(output)})
			return
		}

		c.JSON(200, gin.H{"status": "ok", "message": string(output)})
	})

	api.POST("/firewall/rules", func(c *gin.Context) {
		var req struct {
			Port     string `json:"port"`
			Protocol string `json:"protocol"` // tcp, udp, all
			Action   string `json:"action"`   // allow, deny
		}
		if err := c.BindJSON(&req); err != nil {
			c.JSON(400, gin.H{"error": "Invalid request"})
			return
		}

		portRegex := regexp.MustCompile(`^[0-9:-]+$`)
		if !portRegex.MatchString(req.Port) {
			c.JSON(400, gin.H{"error": "Invalid port format"})
			return
		}

		action := strings.ToLower(req.Action)
		if action != "allow" && action != "deny" {
			c.JSON(400, gin.H{"error": "Invalid action, must be allow or deny"})
			return
		}

		var arg string
		proto := strings.ToLower(req.Protocol)
		if proto == "all" || proto == "" {
			arg = req.Port
		} else if proto == "tcp" || proto == "udp" {
			arg = fmt.Sprintf("%s/%s", req.Port, proto)
		} else {
			c.JSON(400, gin.H{"error": "Invalid protocol, must be tcp, udp, or all"})
			return
		}

		cmd := exec.Command("ufw", action, arg)
		output, err := cmd.CombinedOutput()
		if err != nil {
			c.JSON(500, gin.H{"error": err.Error(), "details": string(output)})
			return
		}

		c.JSON(200, gin.H{"status": "ok", "message": string(output)})
	})

	api.DELETE("/firewall/rules/:index", func(c *gin.Context) {
		indexStr := c.Param("index")
		var index int
		if _, err := fmt.Sscanf(indexStr, "%d", &index); err != nil || index <= 0 {
			c.JSON(400, gin.H{"error": "Invalid index parameter"})
			return
		}

		cmd := exec.Command("ufw", "--force", "delete", indexStr)
		output, err := cmd.CombinedOutput()
		if err != nil {
			c.JSON(500, gin.H{"error": err.Error(), "details": string(output)})
			return
		}

		c.JSON(200, gin.H{"status": "ok", "message": string(output)})
	})
}

func getListeningPorts() []ListeningPort {
	var list []ListeningPort
	cmd := exec.Command("ss", "-tlnup")
	output, err := cmd.CombinedOutput()
	if err != nil {
		return list
	}

	lines := strings.Split(string(output), "\n")
	processRegex := regexp.MustCompile(`users:\(\("([^"]+)",pid=(\d+)`)

	for _, line := range lines {
		line = strings.TrimSpace(line)
		if !strings.HasPrefix(line, "tcp") && !strings.HasPrefix(line, "udp") {
			continue
		}

		fields := strings.Fields(line)
		if len(fields) < 6 {
			continue
		}

		netid := fields[0]    // tcp or udp
		localAddr := fields[4] // e.g. 0.0.0.0:3005 or [::]:8081 or *:6868

		addr := ""
		port := ""
		idxColon := strings.LastIndex(localAddr, ":")
		if idxColon != -1 {
			addr = localAddr[:idxColon]
			port = localAddr[idxColon+1:]
		}

		if idxPercent := strings.Index(addr, "%"); idxPercent != -1 {
			addr = addr[:idxPercent]
		}

		process := "unknown"
		pid := "-"
		processCol := fields[len(fields)-1]
		if match := processRegex.FindStringSubmatch(processCol); len(match) == 3 {
			process = match[1]
			pid = match[2]
		}

		found := false
		for i, item := range list {
			if item.Port == port && item.Protocol == netid && item.Address == addr {
				if item.Process == "unknown" && process != "unknown" {
					list[i].Process = process
					list[i].Pid = pid
				}
				found = true
				break
			}
		}

		if !found {
			list = append(list, ListeningPort{
				Port:     port,
				Protocol: netid,
				Address:  addr,
				Process:  process,
				Pid:      pid,
			})
		}
	}

	return list
}

func getFirewallStatus() FirewallStatus {
	cmd := exec.Command("ufw", "status", "numbered")
	output, err := cmd.CombinedOutput()
	
	enabled := false
	var rules []FirewallRule

	if err == nil {
		lines := strings.Split(string(output), "\n")
		for _, line := range lines {
			line = strings.TrimSpace(line)
			if strings.HasPrefix(line, "Status: active") {
				enabled = true
				continue
			}
			if strings.HasPrefix(line, "Status: inactive") {
				enabled = false
				break
			}

			match := ruleRegex.FindStringSubmatch(line)
			if len(match) == 5 {
				idx := 0
				fmt.Sscanf(match[1], "%d", &idx)
				rules = append(rules, FirewallRule{
					Index:  idx,
					To:     strings.TrimSpace(match[2]),
					Action: strings.TrimSpace(match[3]),
					From:   strings.TrimSpace(match[4]),
				})
			}
		}
	}

	logging := "unknown"
	defaultIncoming := "deny"
	defaultOutgoing := "allow"
	defaultRouted := "deny"

	cmdVerbose := exec.Command("ufw", "status", "verbose")
	outputVerbose, errVerbose := cmdVerbose.CombinedOutput()
	if errVerbose == nil {
		linesVerbose := strings.Split(string(outputVerbose), "\n")
		for _, line := range linesVerbose {
			line = strings.TrimSpace(line)
			if strings.HasPrefix(line, "Logging:") {
				logging = strings.TrimSpace(strings.TrimPrefix(line, "Logging:"))
			} else if strings.HasPrefix(line, "Default:") {
				val := strings.TrimSpace(strings.TrimPrefix(line, "Default:"))
				parts := strings.Split(val, ",")
				for _, part := range parts {
					part = strings.TrimSpace(part)
					if strings.Contains(part, "(incoming)") {
						defaultIncoming = strings.TrimSpace(strings.Split(part, " ")[0])
					} else if strings.Contains(part, "(outgoing)") {
						defaultOutgoing = strings.TrimSpace(strings.Split(part, " ")[0])
					} else if strings.Contains(part, "(routed)") {
						defaultRouted = strings.TrimSpace(strings.Split(part, " ")[0])
					}
				}
			}
		}
	}

	listeningPorts := getListeningPorts()

	return FirewallStatus{
		Enabled:         enabled,
		Logging:         logging,
		DefaultIncoming: defaultIncoming,
		DefaultOutgoing: defaultOutgoing,
		DefaultRouted:   defaultRouted,
		Rules:           rules,
		ListeningPorts:  listeningPorts,
	}
}

func loadSecuritySettings() SecuritySettings {
	defaultSettings := SecuritySettings{
		AutoBanEnabled: true,
		BanThreshold:   1,
		ProbePatterns:  []string{"/.env", ".env.", "/.git", "/wp-config.php", "lock360.php", "lanbai.php", "admin.php", "mah.php", "qing2.php", "alfa.php", "wso.php"},
		TelegramAlerts: true,
	}

	val := getSetting("security_settings", "")
	if val == "" {
		return defaultSettings
	}

	var settings SecuritySettings
	if err := json.Unmarshal([]byte(val), &settings); err != nil {
		return defaultSettings
	}
	return settings
}

func saveSecuritySettings(settings SecuritySettings) error {
	data, err := json.Marshal(settings)
	if err != nil {
		return err
	}
	return saveSetting("security_settings", string(data))
}

func loadSecurityLogs() []SecurityLogEntry {
	logs, err := loadSecurityLogsSQL()
	if err != nil {
		return []SecurityLogEntry{}
	}
	return logs
}

func saveSecurityLogs(logs []SecurityLogEntry) error {
	// Dummy handler to satisfy any residual code
	return nil
}

func getBannedIPs() map[string]bool {
	banned := make(map[string]bool)
	if runtime.GOOS == "windows" {
		return banned
	}

	cmd := exec.Command("ufw", "status", "numbered")
	output, err := cmd.CombinedOutput()
	if err != nil {
		return banned
	}

	lines := strings.Split(string(output), "\n")
	for _, line := range lines {
		line = strings.TrimSpace(line)
		match := ruleRegex.FindStringSubmatch(line)
		if len(match) == 5 {
			action := strings.ToUpper(match[3])
			from := strings.TrimSpace(match[4])
			if strings.Contains(action, "DENY") {
				ipParts := strings.Fields(from)
				if len(ipParts) > 0 {
					cleanIP := ipParts[0]
					if stdnet.ParseIP(cleanIP) != nil {
						banned[cleanIP] = true
					}
				}
			}
		}
	}
	return banned
}

func parseNginxAccessLogLine(line string) (ip, method, uri, ua string, ok bool) {
	line = strings.TrimSpace(line)
	if line == "" {
		return "", "", "", "", false
	}

	parts := strings.SplitN(line, " ", 2)
	if len(parts) < 2 {
		return "", "", "", "", false
	}
	ip = parts[0]

	firstQuote := strings.Index(line, "\"")
	secondQuote := -1
	if firstQuote != -1 {
		secondQuote = strings.Index(line[firstQuote+1:], "\"")
	}

	if firstQuote == -1 || secondQuote == -1 {
		return "", "", "", "", false
	}

	requestStr := line[firstQuote+1 : firstQuote+1+secondQuote]
	reqParts := strings.Split(requestStr, " ")
	if len(reqParts) >= 2 {
		method = reqParts[0]
		uri = reqParts[1]
	}

	lastQuoteOpen := strings.LastIndex(line, "\"")
	if lastQuoteOpen != -1 {
		matchingOpenQuote := strings.LastIndex(line[:lastQuoteOpen], "\"")
		if matchingOpenQuote != -1 && matchingOpenQuote > firstQuote+secondQuote+1 {
			ua = line[matchingOpenQuote+1 : lastQuoteOpen]
		}
	}

	return ip, method, uri, ua, true
}

func runIPSScan(offsets map[string]int64) {
	settings := loadSecuritySettings()

	paths := getDomainPaths()
	nginxLogDir := paths.nginxLogDir

	var logFiles []string
	defaultAccessLog := filepath.Join(nginxLogDir, "access.log")
	if fileExists(defaultAccessLog) {
		logFiles = append(logFiles, defaultAccessLog)
	}

	entries, err := os.ReadDir(nginxLogDir)
	if err == nil {
		for _, entry := range entries {
			if entry.IsDir() {
				continue
			}
			name := entry.Name()
			if strings.HasSuffix(name, "_access.log") {
				logFiles = append(logFiles, filepath.Join(nginxLogDir, name))
			}
		}
	}

	bannedIPs := getBannedIPs()

	var currentAlerts []SpamAlert

	for _, logPath := range logFiles {
		fileInfo, err := os.Stat(logPath)
		if err != nil {
			continue
		}

		size := fileInfo.Size()
		offset, exists := offsets[logPath]

		if !exists {
			offsets[logPath] = size
			continue
		}
		if size < offset {
			offset = 0
		}
		if size == offset {
			continue
		}

		file, err := os.Open(logPath)
		if err != nil {
			continue
		}

		_, err = file.Seek(offset, 0)
		if err != nil {
			file.Close()
			continue
		}

		domain := "Default Server"
		baseName := filepath.Base(logPath)
		if strings.HasSuffix(baseName, "_access.log") {
			domain = strings.TrimSuffix(baseName, "_access.log")
		}

		scanner := bufio.NewScanner(file)
		ipAttempts := make(map[string]int)

		totalRequests := 0
		uniqueIPs := make(map[string]bool)

		for scanner.Scan() {
			line := scanner.Text()
			ip, _, uri, ua, ok := parseNginxAccessLogLine(line)
			if !ok {
				continue
			}

			if stdnet.ParseIP(ip) == nil {
				continue
			}

			if isPrivateOrLocalIP(ip) {
				continue
			}

			// Track request counts for spam detection
			totalRequests++
			uniqueIPs[ip] = true

			// Run intrusion detection (AutoBan) only if enabled
			if settings.AutoBanEnabled {
				isProbe := false
				for _, pattern := range settings.ProbePatterns {
					if strings.Contains(strings.ToLower(uri), strings.ToLower(pattern)) {
						isProbe = true
						break
					}
				}

				if isProbe {
					ipAttempts[ip]++

					if ipAttempts[ip] >= settings.BanThreshold {
						if bannedIPs[ip] {
							continue
						}

						var cfMsg string
						var cfBlocked bool
						// Thử ban qua Cloudflare API
						if domain != "" && domain != "-" && domain != "Default Server" {
							var cfErr error
							cfBlocked, cfErr = banIPCloudflare(ip, domain)
							if cfErr == nil && cfBlocked {
								cfMsg = " & Cloudflare Blocked"
								log.Printf("[IPS] Banned IP %s on Cloudflare for probing %s on domain %s\n", ip, uri, domain)
							} else {
								log.Printf("[IPS] Cloudflare ban failed/not applicable for %s (%v)\n", domain, cfErr)
							}
						}

						actionResult := "Banned"
						if runtime.GOOS == "windows" {
							log.Printf("[IPS SIMULATION] Ban IP %s for probing %s on %s%s\n", ip, uri, domain, cfMsg)
							actionResult = "Simulation Blocked" + cfMsg
						} else {
							var cmd *exec.Cmd
							if strings.Contains(ip, ":") {
								cmd = exec.Command("ufw", "deny", "from", ip, "to", "any")
							} else {
								cmd = exec.Command("ufw", "insert", "1", "deny", "from", ip, "to", "any")
							}
							output, cmdErr := cmd.CombinedOutput()
							if cmdErr != nil {
								log.Printf("[IPS ERROR] Failed to ban IP %s via UFW: %s\n", ip, string(output))
								actionResult = "Failed to Ban UFW"
								if cfBlocked {
									actionResult = "Cloudflare Blocked Only"
								}
							} else {
								log.Printf("[IPS] Banned IP %s via UFW for probing %s on %s\n", ip, uri, domain)
								bannedIPs[ip] = true
								actionResult = "UFW Blocked" + cfMsg
							}
						}

						entry := SecurityLogEntry{
							IP:        ip,
							Timestamp: time.Now(),
							URI:       uri,
							Domain:    domain,
							UserAgent: ua,
							Action:    actionResult,
						}
						_ = logSecurityEventSQL(entry)

						if settings.TelegramAlerts {
							msg := fmt.Sprintf("🛡️ [Security Auto-Ban] VPS: %s\nIP: %s\nAction: %s\nProbed: %s\nDomain: %s\nUser Agent: %s",
								getHostname(), ip, actionResult, uri, domain, ua)
							go sendTelegram(msg)
						}
					}
				}
			}
		}
		file.Close()
		offsets[logPath] = size

		// Check if this domain is being spammed (e.g. > 50 requests in 30s)
		if totalRequests >= 50 {
			uniqueRatio := float64(len(uniqueIPs)) / float64(totalRequests)
			if uniqueRatio > 0.5 || totalRequests >= 150 {
				severity := "medium"
				if totalRequests >= 300 {
					severity = "critical"
				} else if totalRequests >= 150 {
					severity = "high"
				}

				currentAlerts = append(currentAlerts, SpamAlert{
					Domain:       domain,
					RequestCount: totalRequests,
					UniqueIPs:    len(uniqueIPs),
					DetectedAt:   time.Now(),
					Severity:     severity,
				})
			}
		}
	}

	spamAlertsMutex.Lock()
	ActiveSpamAlerts = currentAlerts
	spamAlertsMutex.Unlock()
}

func startIntrusionPreventionSystem() {
	log.Println("🛡️ Starting Intrusion Prevention System (IPS) worker...")
	offsets := make(map[string]int64)

	runIPSScan(offsets)

	ticker := time.NewTicker(30 * time.Second)
	defer ticker.Stop()

	for range ticker.C {
		runIPSScan(offsets)
	}
}

func getHostname() string {
	h, err := os.Hostname()
	if err != nil {
		return "Unknown Host"
	}
	return h
}

type ServerHardenResult struct {
	PHPFPMHardened bool     `json:"php_fpm_hardened"`
	PHPVersions    []string `json:"php_versions"`
	UpdatedVhosts  []string `json:"updated_vhosts"`
	LockedWPSites  []string `json:"locked_wp_sites"`
	SinkholedHosts bool     `json:"sinkholed_hosts"`
	Errors         []string `json:"errors"`
}

func hardenEntireServer() (ServerHardenResult, error) {
	res := ServerHardenResult{
		PHPVersions:   []string{},
		UpdatedVhosts: []string{},
		LockedWPSites: []string{},
		Errors:        []string{},
	}

	if runtime.GOOS == "windows" {
		res.PHPFPMHardened = true
		res.SinkholedHosts = true
		res.UpdatedVhosts = append(res.UpdatedVhosts, "simulation-vhost.conf")
		res.LockedWPSites = append(res.LockedWPSites, "simulation-wp.site")
		return res, nil
	}

	// 1. PHP-FPM Hardening (Vo hieu hoa cac ham he thong nguy hiem)
	phpDir := "/etc/php"
	if entries, err := os.ReadDir(phpDir); err == nil {
		for _, entry := range entries {
			if !entry.IsDir() {
				continue
			}
			ver := entry.Name()
			iniPath := filepath.Join(phpDir, ver, "fpm", "php.ini")
			if _, statErr := os.Stat(iniPath); statErr == nil {
				data, readErr := os.ReadFile(iniPath)
				if readErr == nil {
					content := string(data)
					targetPattern := regexp.MustCompile(`(?m)^;?\s*disable_functions\s*=.*$`)
					newDirective := "disable_functions = exec,passthru,shell_exec,system,proc_open,popen,show_source,symlink,link,dl,pcntl_exec"
					if targetPattern.MatchString(content) {
						content = targetPattern.ReplaceAllString(content, newDirective)
					} else {
						content += "\n" + newDirective + "\n"
					}
					if writeErr := os.WriteFile(iniPath, []byte(content), 0644); writeErr == nil {
						res.PHPVersions = append(res.PHPVersions, ver)
						_ = exec.Command("systemctl", "restart", fmt.Sprintf("php%s-fpm", ver)).Run()
					} else {
						res.Errors = append(res.Errors, fmt.Sprintf("Failed to write php.ini for %s: %v", ver, writeErr))
					}
				}
			}
		}
		if len(res.PHPVersions) > 0 {
			res.PHPFPMHardened = true
		}
	}

	// 2. Nginx Vhosts Hardening (open_basedir & block uploads execution)
	sitesAvailable := "/etc/nginx/sites-available"
	sitesEnabled := "/etc/nginx/sites-enabled"
	enabledSet := make(map[string]bool)

	if enEntries, err := os.ReadDir(sitesEnabled); err == nil {
		for _, e := range enEntries {
			linkPath := filepath.Join(sitesEnabled, e.Name())
			if target, linkErr := os.Readlink(linkPath); linkErr == nil {
				enabledSet[filepath.Base(target)] = true
			} else {
				enabledSet[e.Name()] = true
			}
		}
	}

	if avEntries, err := os.ReadDir(sitesAvailable); err == nil {
		rootRegex := regexp.MustCompile(`(?m)^\s*root\s+([^;]+);`)
		vhostModified := false

		for _, e := range avEntries {
			confName := e.Name()
			if strings.HasSuffix(confName, ".bak") || strings.HasPrefix(confName, "00-default") || !enabledSet[confName] {
				continue
			}

			confPath := filepath.Join(sitesAvailable, confName)
			data, err := os.ReadFile(confPath)
			if err != nil {
				continue
			}
			content := string(data)
			if !strings.Contains(content, "fastcgi_pass") {
				continue
			}

			rootMatch := rootRegex.FindStringSubmatch(content)
			if len(rootMatch) < 2 {
				continue
			}
			docRoot := strings.TrimSpace(rootMatch[1])
			if !strings.HasPrefix(docRoot, "/home/") && !strings.HasPrefix(docRoot, "/var/www/") {
				continue
			}

			parts := strings.Split(docRoot, "/")
			siteBase := docRoot
			if len(parts) >= 3 && parts[1] == "home" {
				siteBase = "/home/" + parts[2]
			} else if len(parts) >= 4 && parts[1] == "var" && parts[2] == "www" {
				siteBase = "/var/www/" + parts[3]
			}

			newContent := content
			changed := false

			// Check open_basedir
			if !strings.Contains(newContent, "open_basedir") {
				openBasedirParam := fmt.Sprintf("\n        fastcgi_param PHP_ADMIN_VALUE \"open_basedir=%s/:/tmp/:/proc/\";", siteBase)
				fastcgiPassRegex := regexp.MustCompile(`(fastcgi_pass\s+[^;]+;)`)
				if fastcgiPassRegex.MatchString(newContent) {
					newContent = fastcgiPassRegex.ReplaceAllString(newContent, "${1}"+openBasedirParam)
					changed = true
				}
			}

			// Check uploads execution block
			if !strings.Contains(newContent, "/(?:uploads|files)/") && !strings.Contains(newContent, "deny all") {
				blockUploads := "\n    # Chan thuc thi file php trong thu muc uploads\n    location ~* /(?:uploads|files)/.*\\.php$ {\n        deny all;\n        access_log off;\n        log_not_found off;\n    }\n\n    # Chan xmlrpc.php\n    location = /xmlrpc.php {\n        deny all;\n        access_log off;\n        log_not_found off;\n    }\n"
				if strings.Contains(newContent, "location / {") {
					newContent = strings.Replace(newContent, "location / {", blockUploads+"    location / {", 1)
					changed = true
				}
			}

			if changed {
				bakFile := confPath + ".bak_sec"
				if _, statErr := os.Stat(bakFile); os.IsNotExist(statErr) {
					_ = os.WriteFile(bakFile, data, 0644)
				}
				if writeErr := os.WriteFile(confPath, []byte(newContent), 0644); writeErr == nil {
					res.UpdatedVhosts = append(res.UpdatedVhosts, confName)
					vhostModified = true
				}
			}
		}

		if vhostModified {
			testCmd := exec.Command("nginx", "-t")
			if testOut, testErr := testCmd.CombinedOutput(); testErr == nil {
				_ = exec.Command("systemctl", "reload", "nginx").Run()
			} else {
				res.Errors = append(res.Errors, fmt.Sprintf("Nginx syntax check failed: %s", string(testOut)))
			}
		}
	}

	// 3. WordPress Core Write Lockdown
	checkRoots := []string{"/home", "/var/www"}
	for _, cr := range checkRoots {
		if subEntries, err := os.ReadDir(cr); err == nil {
			for _, se := range subEntries {
				if !se.IsDir() {
					continue
				}
				sitePath := filepath.Join(cr, se.Name())
				wpConfig := filepath.Join(sitePath, "wp-config.php")
				wpAdmin := filepath.Join(sitePath, "wp-admin")
				wpIncludes := filepath.Join(sitePath, "wp-includes")

				if fileExists(wpConfig) && fileExists(wpAdmin) && fileExists(wpIncludes) {
					_ = exec.Command("chown", "-R", "root:root", wpAdmin, wpIncludes).Run()
					_ = exec.Command("chmod", "-R", "755", wpAdmin, wpIncludes).Run()

					if phpFiles, globErr := filepath.Glob(filepath.Join(sitePath, "*.php")); globErr == nil {
						for _, pf := range phpFiles {
							_ = exec.Command("chown", "root:root", pf).Run()
							_ = exec.Command("chmod", "644", pf).Run()
						}
					}

					uploadsDir := filepath.Join(sitePath, "wp-content", "uploads")
					if fileExists(uploadsDir) {
						_ = exec.Command("chown", "-R", "www-data:www-data", uploadsDir).Run()
					}

					res.LockedWPSites = append(res.LockedWPSites, se.Name())
				}
			}
		}
	}

	// 4. Sinkhole C&C Domains in /etc/hosts
	hostsPath := "/etc/hosts"
	if hostsData, err := os.ReadFile(hostsPath); err == nil {
		hostsContent := string(hostsData)
		if !strings.Contains(hostsContent, "lo61.xyz") {
			hostsContent += "\n127.0.0.1 51la.lo61.xyz lo61.xyz\n"
			if writeErr := os.WriteFile(hostsPath, []byte(hostsContent), 0644); writeErr == nil {
				res.SinkholedHosts = true
			}
		} else {
			res.SinkholedHosts = true
		}
	}

	return res, nil
}
