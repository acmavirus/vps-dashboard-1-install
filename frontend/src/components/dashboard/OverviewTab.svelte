<script lang="ts">
  import { onMount } from "svelte"
  import { 
    Cpu, 
    MemoryStick, 
    HardDrive, 
    Wifi, 
    RotateCcw, 
    Square, 
    Play, 
    Globe, 
    ChevronRight, 
    Box, 
    Terminal, 
    ShieldAlert,
    CheckCircle2,
    AlertCircle,
    Server,
    Activity,
    Layers,
    ArrowUpRight
  } from "lucide-svelte"
  import type { Stats, DomainInfo, ContainerInfo, Pm2Process } from "./types"

  export let stats: Stats | null = null
  export let history: { t: string; v: number }[] = []
  export let handleAction: (service: string, action: string) => void
  export let domainsCount = 0
  export let containersCount = 0
  export let pm2Count = 0
  export let processesCount = 0
  export let switchTab: (tab: string) => void
  export let token: string | null = null
  export let domains: DomainInfo[] = []
  export let containers: ContainerInfo[] = []
  export let pm2: Pm2Process[] = []

  interface SoftwareInfo {
    nginx: string
    php83: string
    php74: string
    mysql: string
    redis: string
  }

  let software: SoftwareInfo | null = null
  let softwareLoading = false

  async function fetchSoftware() {
    if (!token) return
    softwareLoading = true
    try {
      const response = await fetch("/api/software", {
        headers: { Authorization: token }
      })
      if (response.ok) {
        software = await response.json()
      }
    } catch (err) {
      console.error("Error fetching software info:", err)
    } finally {
      softwareLoading = false
    }
  }

  onMount(() => {
    fetchSoftware()
  })

  // Network and Disk speed states
  let lastSent = 0
  let lastRecv = 0
  let uploadSpeed = 0
  let downloadSpeed = 0

  let lastDiskRead = 0
  let lastDiskWrite = 0
  let diskReadSpeed = 0
  let diskWriteSpeed = 0

  $: {
    if (stats) {
      if (lastSent > 0) {
        uploadSpeed = Math.max((stats.net_sent - lastSent) / 3, 0)
      }
      if (lastRecv > 0) {
        downloadSpeed = Math.max((stats.net_recv - lastRecv) / 3, 0)
      }
      lastSent = stats.net_sent
      lastRecv = stats.net_recv

      if (lastDiskRead > 0) {
        diskReadSpeed = Math.max((stats.disk_read - lastDiskRead) / 3, 0)
      }
      if (lastDiskWrite > 0) {
        diskWriteSpeed = Math.max((stats.disk_write - lastDiskWrite) / 3, 0)
      }
      lastDiskRead = stats.disk_read
      lastDiskWrite = stats.disk_write
    }
  }

  function formatSpeed(bytesPerSec: number) {
    if (bytesPerSec < 1024) return `${bytesPerSec.toFixed(1)} B/s`
    const kb = bytesPerSec / 1024
    if (kb < 1024) return `${kb.toFixed(2)} KB/s`
    const mb = kb / 1024
    return `${mb.toFixed(2)} MB/s`
  }

  function formatBytes(bytes: number) {
    if (!bytes) return "0 B"
    const gbVal = bytes / 1073741824
    if (gbVal < 1024) return `${gbVal.toFixed(2)} GB`
    const tbVal = gbVal / 1024
    return `${tbVal.toFixed(2)} TB`
  }

  const formatMB = (bytes: number) => {
    return bytes ? `${Math.floor(bytes / 1048576)}` : "0"
  }

  // Dimensions of SVG Area Chart
  const width = 800
  const height = 180
  const padding = { top: 10, right: 10, bottom: 25, left: 35 }

  $: points = history.map((d, i) => {
    const x = padding.left + (i / Math.max(history.length - 1, 1)) * (width - padding.left - padding.right)
    const y = height - padding.bottom - (d.v / 100) * (height - padding.top - padding.bottom)
    return { x, y, t: d.t, v: d.v }
  })

  $: pathData = points.length > 0 
    ? `M ${points[0].x} ${points[0].y} ` + points.slice(1).map(p => `L ${p.x} ${p.y}`).join(' ') 
    : ''

  $: areaData = points.length > 0 
    ? `${pathData} L ${points[points.length-1].x} ${height - padding.bottom} L ${points[0].x} ${height - padding.bottom} Z`
    : ''

  let activeTooltip: typeof points[0] | null = null
  let tooltipX = 0
  let tooltipY = 0

  function handleMouseMove(e: MouseEvent) {
    if (points.length === 0) return
    const rect = (e.currentTarget as SVGElement).getBoundingClientRect()
    const mouseX = ((e.clientX - rect.left) / rect.width) * width
    
    let closest = points[0]
    let minDiff = Math.abs(points[0].x - mouseX)
    
    for (const p of points) {
      const diff = Math.abs(p.x - mouseX)
      if (diff < minDiff) {
        minDiff = diff
        closest = p
      }
    }
    
    activeTooltip = closest
    tooltipX = (closest.x / width) * rect.width
    tooltipY = (closest.y / height) * rect.height
  }

  function handleMouseLeave() {
    activeTooltip = null
  }

  // Calculate Load status as percentage of Load1 / CPUCores
  $: loadPercent = stats ? Math.min((stats.load_1 / Math.max(stats.cpu_cores, 1)) * 100, 100) : 0

  // Domain pulse metrics calculated from real data
  $: totalDomains = domains.length > 0 ? domains.length : domainsCount
  $: okCount = domains.filter(d => d.code === 200 || (!d.code && d.status === "online")).length
  $: redirectCount = domains.filter(d => d.code >= 300 && d.code < 400).length
  $: clientErrorCount = domains.filter(d => d.code >= 400 && d.code < 500).length
  $: serverErrorCount = domains.filter(d => d.code >= 500 && d.code < 600).length
  $: offlineCount = domains.filter(d => d.code === 0 || d.status === "offline").length
  $: okPercent = totalDomains > 0 ? ((okCount / totalDomains) * 100).toFixed(1) : "100"

  // Load percentages relative to CPU cores
  $: load1Percent = stats && stats.cpu_cores ? Math.min((stats.load_1 / stats.cpu_cores) * 100, 100) : 0
  $: load5Percent = stats && stats.cpu_cores ? Math.min((stats.load_5 / stats.cpu_cores) * 100, 100) : 0
  $: load15Percent = stats && stats.cpu_cores ? Math.min((stats.load_15 / stats.cpu_cores) * 100, 100) : 0

  // System uptime formatter
  function formatUptimeDays(seconds: number | undefined) {
    if (!seconds) return "--"
    const days = Math.floor(seconds / 86400)
    const hours = Math.floor((seconds % 86400) / 3600)
    return days > 0 ? `${days} ngày ${hours}h` : `${hours}h`
  }

  // Active services
  $: activeContainers = containers.filter(c => c.status && (c.status.toLowerCase().includes("up") || c.status.toLowerCase().includes("running"))).length
  $: onlinePm2 = pm2.filter(p => p.status === "online").length
</script>

<div class="space-y-6">

  <!-- Section 1: KPI Metrics Grid (Domain Pulse & Health - 6 cards inspired by dashboard) -->
  <div class="space-y-3">
    <div class="flex items-center justify-between">
      <div class="flex items-center gap-2">
        <Globe size={16} class="text-indigo-500" />
        <h3 class="text-sm font-bold text-foreground">Sức Khỏe Tên Miền & Phản Hồi HTTP</h3>
      </div>
      <button 
        type="button" 
        on:click={() => switchTab("domains")}
        class="text-xs text-indigo-500 hover:text-indigo-400 flex items-center gap-1 font-medium transition-colors"
      >
        <span>Quản lý tên miền</span>
        <ChevronRight size={13} />
      </button>
    </div>

    <div class="grid grid-cols-2 sm:grid-cols-3 lg:grid-cols-6 gap-3">
      <!-- Total Domains -->
      <button
        type="button"
        on:click={() => switchTab("domains")}
        class="rounded-2xl border border-border bg-card p-4 text-left transition hover:border-indigo-500/50 hover:bg-secondary/10 group cursor-pointer"
      >
        <div class="text-[10px] font-semibold text-muted-foreground uppercase tracking-wider mb-1">Tổng Domain</div>
        <div class="text-2xl lg:text-3xl font-extrabold text-foreground font-mono">{totalDomains}</div>
        <div class="text-[10px] text-muted-foreground mt-1 flex items-center gap-1">
          <span class="w-1.5 h-1.5 rounded-full bg-indigo-500"></span> Nginx vhosts
        </div>
      </button>

      <!-- 200 OK -->
      <button
        type="button"
        on:click={() => switchTab("domains")}
        class="rounded-2xl border border-emerald-500/30 bg-card p-4 text-left transition hover:border-emerald-500/60 hover:bg-emerald-500/5 group cursor-pointer"
      >
        <div class="text-[10px] font-semibold text-emerald-500 uppercase tracking-wider mb-1">200 OK</div>
        <div class="text-2xl lg:text-3xl font-extrabold text-emerald-500 font-mono">{okCount}</div>
        <div class="text-[10px] text-emerald-500/80 mt-1">{okPercent}% hoạt động tốt</div>
      </button>

      <!-- 3xx Redirect -->
      <button
        type="button"
        on:click={() => switchTab("domains")}
        class="rounded-2xl border border-sky-500/30 bg-card p-4 text-left transition hover:border-sky-500/60 hover:bg-sky-500/5 group cursor-pointer"
      >
        <div class="text-[10px] font-semibold text-sky-500 uppercase tracking-wider mb-1">3xx Chuyển hướng</div>
        <div class="text-2xl lg:text-3xl font-extrabold text-sky-500 font-mono">{redirectCount}</div>
        <div class="text-[10px] text-sky-500/80 mt-1">Redirect bình thường</div>
      </button>

      <!-- 4xx Client Error -->
      <button
        type="button"
        on:click={() => switchTab("domains")}
        class="rounded-2xl border border-amber-500/30 bg-card p-4 text-left transition hover:border-amber-500/60 hover:bg-amber-500/5 group cursor-pointer"
      >
        <div class="text-[10px] font-semibold text-amber-500 uppercase tracking-wider mb-1">4xx Lỗi Khách</div>
        <div class="text-2xl lg:text-3xl font-extrabold text-amber-500 font-mono">{clientErrorCount}</div>
        <div class="text-[10px] text-amber-500/80 mt-1">403 Forbidden / 404</div>
      </button>

      <!-- 5xx Server Error -->
      <button
        type="button"
        on:click={() => switchTab("domains")}
        class="rounded-2xl border border-rose-500/30 bg-card p-4 text-left transition hover:border-rose-500/60 hover:bg-rose-500/5 group cursor-pointer"
      >
        <div class="text-[10px] font-semibold text-rose-500 uppercase tracking-wider mb-1">5xx Lỗi Server</div>
        <div class="text-2xl lg:text-3xl font-extrabold text-rose-500 font-mono">{serverErrorCount}</div>
        <div class="text-[10px] text-rose-500/80 mt-1">{serverErrorCount === 0 ? "Không có lỗi 500" : "Cần kiểm tra ngay"}</div>
      </button>

      <!-- Unreachable 000 -->
      <button
        type="button"
        on:click={() => switchTab("domains")}
        class="rounded-2xl border border-border bg-card p-4 text-left transition hover:border-border/80 hover:bg-secondary/10 group cursor-pointer"
      >
        <div class="text-[10px] font-semibold text-muted-foreground uppercase tracking-wider mb-1">000 Chưa kết nối</div>
        <div class="text-2xl lg:text-3xl font-extrabold text-foreground font-mono">{offlineCount}</div>
        <div class="text-[10px] text-muted-foreground mt-1">Chưa trỏ DNS/Internal</div>
      </button>
    </div>
  </div>

  <!-- Section 2: VPS Hardware & Resources Health (3 Cards breakdown) -->
  <div class="grid grid-cols-1 md:grid-cols-3 gap-6">
    <!-- Card 1: CPU & Load Average -->
    <div class="rounded-2xl border border-border bg-card p-5 flex flex-col justify-between">
      <div>
        <div class="flex items-center justify-between mb-4">
          <div class="flex items-center gap-2">
            <span class="p-2 rounded-lg bg-indigo-500/10 text-indigo-500">
              <Cpu size={20} />
            </span>
            <div>
              <h3 class="text-sm font-bold text-foreground">CPU & Load Average</h3>
              <p class="text-[11px] text-muted-foreground">
                {stats?.cpu_cores ?? "--"} Cores (Ngưỡng an toàn &lt; {stats?.cpu_cores ?? 4}.0)
              </p>
            </div>
          </div>
          <span class="px-2.5 py-1 rounded-md text-xs font-mono font-bold bg-secondary text-indigo-400">
            {stats ? stats.load_1.toFixed(2) : "0.00"} / {stats?.cpu_cores ?? 4}.0
          </span>
        </div>

        <div class="space-y-3">
          <div>
            <div class="flex justify-between text-xs font-mono text-foreground mb-1">
              <span>1 Phút: {stats ? stats.load_1.toFixed(2) : "0.00"}</span>
              <span class="text-indigo-400">{load1Percent.toFixed(1)}%</span>
            </div>
            <div class="w-full bg-secondary rounded-full h-2 overflow-hidden">
              <div class="bg-indigo-500 h-2 rounded-full transition-all duration-500" style="width: {load1Percent}%"></div>
            </div>
          </div>
          <div>
            <div class="flex justify-between text-xs font-mono text-foreground mb-1">
              <span>5 Phút: {stats ? stats.load_5.toFixed(2) : "0.00"}</span>
              <span class="text-indigo-400/80">{load5Percent.toFixed(1)}%</span>
            </div>
            <div class="w-full bg-secondary rounded-full h-2 overflow-hidden">
              <div class="bg-indigo-400 h-2 rounded-full transition-all duration-500" style="width: {load5Percent}%"></div>
            </div>
          </div>
          <div>
            <div class="flex justify-between text-xs font-mono text-foreground mb-1">
              <span>15 Phút: {stats ? stats.load_15.toFixed(2) : "0.00"}</span>
              <span class="text-indigo-400/60">{load15Percent.toFixed(1)}%</span>
            </div>
            <div class="w-full bg-secondary rounded-full h-2 overflow-hidden">
              <div class="bg-indigo-300 h-2 rounded-full transition-all duration-500" style="width: {load15Percent}%"></div>
            </div>
          </div>
        </div>
      </div>
      
      <div class="mt-4 pt-3 border-t border-border text-xs font-mono text-muted-foreground flex items-center justify-between">
        <span>⏱️ {formatUptimeDays(stats?.uptime)} up</span>
        <span class="text-foreground font-semibold">{stats?.cpu !== undefined ? stats.cpu.toFixed(1) : "0"}% CPU Active</span>
      </div>
    </div>

    <!-- Card 2: RAM & Swap Memory -->
    <div class="rounded-2xl border border-border bg-card p-5 flex flex-col justify-between">
      <div>
        <div class="flex items-center justify-between mb-4">
          <div class="flex items-center gap-2">
            <span class="p-2 rounded-lg bg-emerald-500/10 text-emerald-500">
              <MemoryStick size={20} />
            </span>
            <div>
              <h3 class="text-sm font-bold text-foreground">Bộ Nhớ RAM & Swap</h3>
              <p class="text-[11px] text-muted-foreground">Tổng RAM: {stats ? formatBytes(stats.ram_total) : "--"}</p>
            </div>
          </div>
          <span class="px-2.5 py-1 rounded-md text-xs font-mono font-bold bg-secondary text-emerald-400">
            {stats?.ram !== undefined ? stats.ram.toFixed(1) : "0"}%
          </span>
        </div>

        <div class="space-y-4">
          <div>
            <div class="flex justify-between text-xs font-mono text-foreground mb-1">
              <span>RAM Đã Dùng: {stats ? formatBytes(stats.ram_used) : "0 GB"}</span>
              <span class="text-emerald-500">Trống: {stats ? formatBytes(Math.max(stats.ram_total - stats.ram_used, 0)) : "0 GB"}</span>
            </div>
            <div class="w-full bg-secondary rounded-full h-2.5 overflow-hidden">
              <div class="bg-gradient-to-r from-emerald-500 to-teal-400 h-2.5 rounded-full transition-all duration-500" style="width: {stats?.ram ?? 0}%"></div>
            </div>
          </div>

          <div>
            <div class="flex justify-between text-xs font-mono text-foreground mb-1">
              <span>Swap Đã Dùng: {stats ? formatBytes(stats.swap_used) : "0 GB"}</span>
              <span class="text-amber-500">Tổng: {stats ? formatBytes(stats.swap_total) : "0 GB"}</span>
            </div>
            <div class="w-full bg-secondary rounded-full h-2 overflow-hidden">
              <div class="bg-amber-500 h-2 rounded-full transition-all duration-500" style="width: {stats?.swap_percent ?? 0}%"></div>
            </div>
          </div>
        </div>
      </div>

      <div class="mt-4 pt-3 border-t border-border text-xs text-muted-foreground flex justify-between">
        <span>Khả dụng: <strong class="text-emerald-500">{stats ? formatBytes(Math.max(stats.ram_total - stats.ram_used, 0)) : "--"}</strong></span>
        <span>Swap rảnh: <strong class="text-foreground">{stats ? formatBytes(Math.max(stats.swap_total - stats.swap_used, 0)) : "--"}</strong></span>
      </div>
    </div>

    <!-- Card 3: Storage & Quick Counter -->
    <div class="rounded-2xl border border-border bg-card p-5 flex flex-col justify-between">
      <div>
        <div class="flex items-center justify-between mb-4">
          <div class="flex items-center gap-2">
            <span class="p-2 rounded-lg bg-sky-500/10 text-sky-500">
              <HardDrive size={20} />
            </span>
            <div>
              <h3 class="text-sm font-bold text-foreground">Dung Lượng Ổ Cứng</h3>
              <p class="text-[11px] text-muted-foreground">Root Partition (SSD/NVMe)</p>
            </div>
          </div>
          <span class="px-2.5 py-1 rounded-md text-xs font-mono font-bold bg-secondary text-sky-400">
            {stats?.disk !== undefined ? stats.disk.toFixed(0) : "0"}%
          </span>
        </div>

        <div class="space-y-4">
          <div>
            <div class="flex justify-between text-xs font-mono text-foreground mb-1">
              <span>Đã Dùng: {stats ? formatBytes(stats.disk_used) : "0 GB"}</span>
              <span class="text-sky-500">Tổng: {stats ? formatBytes(stats.disk_total) : "0 GB"}</span>
            </div>
            <div class="w-full bg-secondary rounded-full h-2.5 overflow-hidden">
              <div class="bg-gradient-to-r from-sky-500 to-indigo-500 h-2.5 rounded-full transition-all duration-500" style="width: {stats?.disk ?? 0}%"></div>
            </div>
          </div>

          <div class="grid grid-cols-2 gap-2 text-xs font-mono pt-1">
            <div class="p-2.5 rounded-xl bg-secondary/30 border border-border/60">
              <div class="text-muted-foreground text-[10px] uppercase">CÒN TRỐNG</div>
              <div class="text-foreground font-bold text-sm mt-0.5">{stats ? formatBytes(Math.max(stats.disk_total - stats.disk_used, 0)) : "--"}</div>
            </div>
            <button 
              type="button"
              on:click={() => switchTab("docker")}
              class="p-2.5 rounded-xl bg-secondary/30 border border-border/60 text-left hover:border-emerald-500/40 transition group cursor-pointer"
            >
              <div class="text-muted-foreground text-[10px] uppercase flex items-center justify-between">
                <span>DOCKER APPS</span>
                <ChevronRight size={12} class="opacity-0 group-hover:opacity-100 transition" />
              </div>
              <div class="text-emerald-500 font-bold text-sm mt-0.5">{activeContainers} Đang chạy</div>
            </button>
          </div>
        </div>
      </div>

      <div class="mt-4 pt-3 border-t border-border text-xs text-muted-foreground flex justify-between items-center">
        <button type="button" on:click={() => switchTab("nodes")} class="hover:text-foreground transition flex items-center gap-1">
          <span>PM2 Services: <strong class="text-indigo-400">{onlinePm2} Online</strong></span>
        </button>
        <span class="text-emerald-500 text-[11px] font-medium">Hệ thống an toàn</span>
      </div>
    </div>
  </div>
  <!-- Top Row: Sys Status & Disk -->
  <div class="grid grid-cols-1 gap-6 lg:grid-cols-3">
    <!-- Sys Status Card -->
    <div class="lg:col-span-2 rounded-2xl border border-border bg-card p-6 flex flex-col justify-between">
      <div class="mb-4">
        <h3 class="text-sm font-bold text-foreground">Sys Status</h3>
      </div>
      <div class="grid grid-cols-3 gap-4 py-2">
        <!-- Dial 1: Load Status -->
        <div class="flex flex-col items-center text-center space-y-3">
          <div class="relative flex items-center justify-center w-24 h-24 sm:w-28 sm:h-28">
            <svg class="w-full h-full transform -rotate-90">
              <circle
                cx="56"
                cy="56"
                r="42"
                stroke="hsl(var(--secondary))"
                stroke-width="6"
                fill="transparent"
              />
              <circle
                cx="56"
                cy="56"
                r="42"
                stroke="#10b981"
                stroke-width="6"
                stroke-dasharray={2 * Math.PI * 42}
                stroke-dashoffset={2 * Math.PI * 42 * (1 - loadPercent / 100)}
                stroke-linecap="round"
                fill="transparent"
              />
            </svg>
            <span class="absolute text-sm font-bold tabular-nums text-foreground">{stats ? stats.load_1.toFixed(2) : "0.00"}</span>
          </div>
          <div>
            <p class="text-[10px] font-semibold text-foreground">
              {#if stats}
                5m: {stats.load_5.toFixed(2)} | 15m: {stats.load_15.toFixed(2)}
              {:else}
                --
              {/if}
            </p>
            <p class="text-[10px] text-muted-foreground">Load average</p>
          </div>
        </div>

        <!-- Dial 2: CPU Usage -->
        <div class="flex flex-col items-center text-center space-y-3">
          <div class="relative flex items-center justify-center w-24 h-24 sm:w-28 sm:h-28">
            <svg class="w-full h-full transform -rotate-90">
              <circle
                cx="56"
                cy="56"
                r="42"
                stroke="hsl(var(--secondary))"
                stroke-width="6"
                fill="transparent"
              />
              <circle
                cx="56"
                cy="56"
                r="42"
                stroke="#3b82f6"
                stroke-width="6"
                stroke-dasharray={2 * Math.PI * 42}
                stroke-dashoffset={2 * Math.PI * 42 * (1 - (stats?.cpu ?? 0) / 100)}
                stroke-linecap="round"
                fill="transparent"
              />
            </svg>
            <span class="absolute text-base font-bold tabular-nums text-foreground">{stats?.cpu !== undefined ? stats.cpu.toFixed(1) : "--"}%</span>
          </div>
          <div>
            <p class="text-xs font-semibold text-foreground">{stats ? `${stats.cpu_cores} Core(s)` : "--"}</p>
            <p class="text-[10px] text-muted-foreground">CPU usage</p>
          </div>
        </div>

        <!-- Dial 3: RAM Usage -->
        <div class="flex flex-col items-center text-center space-y-3">
          <div class="relative flex items-center justify-center w-24 h-24 sm:w-28 sm:h-28">
            <svg class="w-full h-full transform -rotate-90">
              <circle
                cx="56"
                cy="56"
                r="42"
                stroke="hsl(var(--secondary))"
                stroke-width="6"
                fill="transparent"
              />
              <circle
                cx="56"
                cy="56"
                r="42"
                stroke="#f59e0b"
                stroke-width="6"
                stroke-dasharray={2 * Math.PI * 42}
                stroke-dashoffset={2 * Math.PI * 42 * (1 - (stats?.ram ?? 0) / 100)}
                stroke-linecap="round"
                fill="transparent"
              />
            </svg>
            <span class="absolute text-base font-bold tabular-nums text-foreground">{stats?.ram !== undefined ? stats.ram.toFixed(1) : "--"}%</span>
          </div>
          <div>
            <p class="text-xs font-semibold text-foreground">
              {#if stats}
                {formatMB(stats.ram_used)} / {formatMB(stats.ram_total)} MB
              {:else}
                --
              {/if}
            </p>
            <p class="text-[10px] text-muted-foreground">RAM usage</p>
            {#if stats && stats.swap_total > 0}
              <p class="text-[8px] text-muted-foreground/60 mt-1 font-mono">
                Swap: {formatMB(stats.swap_used)}/{formatMB(stats.swap_total)}M ({stats.swap_percent.toFixed(0)}%)
              </p>
            {/if}
          </div>
        </div>
      </div>
    </div>

    <!-- Disk Card -->
    <div class="rounded-2xl border border-border bg-card p-6 flex flex-col justify-between">
      <div class="mb-4">
        <h3 class="text-sm font-bold text-foreground">Disk</h3>
      </div>
      <div class="flex items-center justify-between gap-4 py-1">
        <!-- Disk Progress Bars -->
        <div class="flex-1 space-y-4">
          <div>
            <div class="flex items-center justify-between text-xs mb-1">
              <span class="font-semibold text-foreground">/</span>
              <span class="text-emerald-500 font-bold">{stats?.disk !== undefined ? stats.disk.toFixed(0) : "0"}%</span>
            </div>
            <div class="h-2 w-full rounded-full bg-secondary overflow-hidden">
              <div class="h-full rounded-full bg-emerald-500" style="width: {stats?.disk ?? 0}%" />
            </div>
            <p class="text-[10px] text-muted-foreground mt-1">
              {#if stats}
                {formatBytes(stats.disk_used)} / {formatBytes(stats.disk_total)}
              {:else}
                --
              {/if}
            </p>
          </div>
        </div>

        <!-- Disk Concentric SVG Ring -->
        <div class="shrink-0 relative w-24 h-24 flex items-center justify-center">
          <svg class="w-full h-full transform -rotate-90">
            <circle
              cx="48"
              cy="48"
              r="38"
              stroke="hsl(var(--secondary))"
              stroke-width="5"
              fill="transparent"
            />
            <circle
              cx="48"
              cy="48"
              r="38"
              stroke="#10b981"
              stroke-width="5"
              stroke-dasharray={2 * Math.PI * 38}
              stroke-dashoffset={2 * Math.PI * 38 * (1 - (stats?.disk ?? 0) / 100)}
              stroke-linecap="round"
              fill="transparent"
            />
            <circle
              cx="48"
              cy="48"
              r="28"
              stroke="hsl(var(--secondary))"
              stroke-width="3"
              fill="transparent"
            />
          </svg>
          <div class="absolute text-center">
            <span class="text-xs font-bold block text-emerald-500">{stats?.disk !== undefined ? stats.disk.toFixed(0) : "0"}%</span>
            <span class="text-[9px] text-muted-foreground block font-mono">Used</span>
          </div>
        </div>
      </div>
    </div>
  </div>

  <!-- Middle Row: Overview Stats -->
  <div class="space-y-3">
    <h3 class="text-sm font-bold text-foreground">Overview</h3>
    <div class="grid grid-cols-2 gap-4 lg:grid-cols-4">
      <!-- Sites -->
      <div class="flex items-center justify-between rounded-2xl border border-border bg-card p-5">
        <div class="space-y-1">
          <p class="text-[10px] font-semibold text-muted-foreground uppercase tracking-wider">Site</p>
          <p class="text-2xl font-bold tracking-tight text-foreground">{domainsCount}</p>
        </div>
        <button 
          type="button"
          on:click={() => switchTab("domains")}
          class="flex h-7 w-7 items-center justify-center rounded-lg bg-secondary text-muted-foreground hover:bg-primary hover:text-primary-foreground transition-colors"
        >
          <ChevronRight size={16} />
        </button>
      </div>

      <!-- Docker -->
      <div class="flex items-center justify-between rounded-2xl border border-border bg-card p-5">
        <div class="space-y-1">
          <p class="text-[10px] font-semibold text-muted-foreground uppercase tracking-wider">Docker</p>
          <p class="text-2xl font-bold tracking-tight text-foreground">{containersCount}</p>
        </div>
        <button 
          type="button"
          on:click={() => switchTab("docker")}
          class="flex h-7 w-7 items-center justify-center rounded-lg bg-secondary text-muted-foreground hover:bg-primary hover:text-primary-foreground transition-colors"
        >
          <ChevronRight size={16} />
        </button>
      </div>

      <!-- Nodes PM2 -->
      <div class="flex items-center justify-between rounded-2xl border border-border bg-card p-5">
        <div class="space-y-1">
          <p class="text-[10px] font-semibold text-muted-foreground uppercase tracking-wider">Nodes (PM2)</p>
          <p class="text-2xl font-bold tracking-tight text-foreground">{pm2Count}</p>
        </div>
        <button 
          type="button"
          on:click={() => switchTab("nodes")}
          class="flex h-7 w-7 items-center justify-center rounded-lg bg-secondary text-muted-foreground hover:bg-primary hover:text-primary-foreground transition-colors"
        >
          <ChevronRight size={16} />
        </button>
      </div>

      <!-- System Processes -->
      <div class="flex items-center justify-between rounded-2xl border border-border bg-card p-5">
        <div class="space-y-1">
          <p class="text-[10px] font-semibold text-muted-foreground uppercase tracking-wider">Monitor</p>
          <p class="text-2xl font-bold tracking-tight text-foreground">{processesCount}</p>
        </div>
        <button 
          type="button"
          on:click={() => switchTab("processes")}
          class="flex h-7 w-7 items-center justify-center rounded-lg bg-secondary text-muted-foreground hover:bg-primary hover:text-primary-foreground transition-colors"
        >
          <ChevronRight size={16} />
        </button>
      </div>
    </div>
  </div>

  <!-- Services & Containers Drawer (Quick Fleet like dashboard) -->
  <div class="grid grid-cols-1 lg:grid-cols-2 gap-6">
    <!-- Docker Containers -->
    <div class="rounded-2xl border border-border bg-card p-5 flex flex-col justify-between">
      <div>
        <div class="flex items-center justify-between mb-4 pb-2 border-b border-border">
          <div class="flex items-center gap-2">
            <span class="p-2 rounded-lg bg-blue-500/10 text-blue-500">
              <Box size={18} />
            </span>
            <div>
              <h3 class="text-sm font-bold text-foreground">Docker Containers Đang Chạy</h3>
              <p class="text-xs text-muted-foreground">{activeContainers} / {containers.length} containers active</p>
            </div>
          </div>
          <button 
            type="button" 
            on:click={() => switchTab("docker")}
            class="px-2.5 py-1 rounded-md text-[10px] font-mono bg-blue-500/10 text-blue-500 border border-blue-500/20 hover:bg-blue-500/20 transition flex items-center gap-1"
          >
            <span>DOCKER TAB</span>
            <ChevronRight size={11} />
          </button>
        </div>

        {#if containers.length === 0}
          <div class="py-8 text-center text-xs text-muted-foreground">
            Chưa có container Docker nào hoặc Docker service chưa chạy.
          </div>
        {:else}
          <div class="space-y-2 max-h-64 overflow-y-auto pr-1">
            {#each containers.slice(0, 6) as container}
              {@const isRunning = container.status && (container.status.toLowerCase().includes("up") || container.status.toLowerCase().includes("running"))}
              <div class="p-3 rounded-xl bg-secondary/20 border border-border/60 flex items-start justify-between gap-3 text-xs">
                <div class="min-w-0">
                  <div class="font-bold text-foreground font-mono flex items-center gap-1.5 truncate">
                    <span class="w-2 h-2 rounded-full {isRunning ? 'bg-emerald-500 animate-pulse' : 'bg-zinc-500'}"></span>
                    <span class="truncate" title={container.name}>{container.name}</span>
                  </div>
                  <div class="text-[11px] text-muted-foreground font-mono mt-0.5 truncate" title={container.image || container.status}>
                    {container.image || "Image N/A"}
                  </div>
                </div>
                <div class="shrink-0 text-right">
                  <span class="px-2 py-0.5 rounded text-[10px] font-mono whitespace-nowrap {isRunning ? 'bg-emerald-500/10 text-emerald-500' : 'bg-zinc-500/10 text-zinc-400'}">
                    {container.status || (isRunning ? 'Running' : 'Stopped')}
                  </span>
                  {#if container.cpu || container.mem}
                    <div class="text-[10px] text-muted-foreground font-mono mt-0.5">
                      {container.cpu ? `CPU: ${container.cpu}` : ''} {container.mem ? `| ${container.mem}` : ''}
                    </div>
                  {/if}
                </div>
              </div>
            {/each}
          </div>
        {/if}
      </div>

      {#if containers.length > 6}
        <button 
          type="button"
          on:click={() => switchTab("docker")}
          class="mt-3 pt-2 border-t border-border text-center text-xs text-indigo-500 hover:text-indigo-400 transition"
        >
          Xem tất cả {containers.length} containers →
        </button>
      {/if}
    </div>

    <!-- PM2 Fleet -->
    <div class="rounded-2xl border border-border bg-card p-5 flex flex-col justify-between">
      <div>
        <div class="flex items-center justify-between mb-4 pb-2 border-b border-border">
          <div class="flex items-center gap-2">
            <span class="p-2 rounded-lg bg-emerald-500/10 text-emerald-500">
              <Activity size={18} />
            </span>
            <div>
              <h3 class="text-sm font-bold text-foreground">PM2 Process Fleet</h3>
              <p class="text-xs text-muted-foreground">{onlinePm2} / {pm2.length} process online</p>
            </div>
          </div>
          <button 
            type="button" 
            on:click={() => switchTab("nodes")}
            class="px-2.5 py-1 rounded-md text-[10px] font-mono bg-emerald-500/10 text-emerald-500 border border-emerald-500/20 hover:bg-emerald-500/20 transition flex items-center gap-1"
          >
            <span>NODES TAB</span>
            <ChevronRight size={11} />
          </button>
        </div>

        {#if pm2.length === 0}
          <div class="py-8 text-center text-xs text-muted-foreground">
            Chưa có tiến trình PM2 (Node.js/Python) nào đang quản lý.
          </div>
        {:else}
          <div class="space-y-2 max-h-64 overflow-y-auto pr-1">
            {#each pm2.slice(0, 6) as proc}
              {@const isOnline = proc.status === "online"}
              <div class="p-2.5 rounded-xl bg-secondary/20 border border-border/60 flex items-center justify-between text-xs font-mono">
                <div class="flex items-center gap-2 min-w-0">
                  <span class="w-2 h-2 rounded-full {isOnline ? 'bg-emerald-500 animate-pulse' : 'bg-zinc-500'}"></span>
                  <span class="font-semibold text-foreground truncate" title={proc.name}>{proc.name}</span>
                </div>
                <div class="flex items-center gap-2 text-[11px] shrink-0">
                  {#if proc.monit?.memory}
                    <span class="text-muted-foreground text-[10px]">
                      {Math.round(proc.monit.memory / 1048576)} MB
                    </span>
                  {/if}
                  <span class="px-2 py-0.5 rounded text-[10px] {isOnline ? 'bg-emerald-500/10 text-emerald-500' : 'bg-zinc-500/10 text-zinc-400'}">
                    {proc.status}
                  </span>
                </div>
              </div>
            {/each}
          </div>
        {/if}
      </div>

      {#if pm2.length > 6}
        <button 
          type="button"
          on:click={() => switchTab("nodes")}
          class="mt-3 pt-2 border-t border-border text-center text-xs text-indigo-500 hover:text-indigo-400 transition"
        >
          Xem tất cả {pm2.length} process PM2 →
        </button>
      {/if}
    </div>
  </div>

  <!-- Bottom Row: Software & Network Chart -->
  <div class="grid grid-cols-1 gap-6 lg:grid-cols-2">
    <!-- Left Column: Software + System Info stacked -->
    <div class="space-y-6">
      <!-- Software Card -->
      <div class="rounded-2xl border border-border bg-card p-6 flex flex-col justify-between">
        <div class="mb-4">
          <h3 class="text-sm font-bold text-foreground">Software</h3>
        </div>
        <div class="grid grid-cols-1 sm:grid-cols-2 gap-4">
          <!-- Nginx -->
          <div class="flex items-center justify-between rounded-xl border border-border bg-secondary/10 p-4">
            <div class="flex items-center gap-3">
              <span class="flex h-9 w-9 items-center justify-center rounded-lg bg-emerald-500/10 text-emerald-500 text-sm font-bold">N</span>
              <div class="max-w-[150px] truncate">
                <p class="text-xs font-semibold text-foreground truncate" title={software ? software.nginx : "Loading..."}>
                  {software ? software.nginx : "Loading..."}
                </p>
                <p class="text-[10px] text-muted-foreground">Web Server</p>
              </div>
            </div>
            <div class="flex items-center gap-2">
              <span class="h-2.5 w-2.5 rounded-full {software && software.nginx !== 'Not Installed' ? 'bg-emerald-500 animate-pulse' : 'bg-zinc-500'}" />
              {#if software && software.nginx !== 'Not Installed'}
                <div class="flex gap-1">
                  <button on:click={() => handleAction("nginx", "restart")} class="p-1 hover:text-blue-500 transition-colors" title="Restart">
                    <RotateCcw size={12} />
                  </button>
                  <button on:click={() => handleAction("nginx", "stop")} class="p-1 hover:text-rose-500 transition-colors" title="Stop">
                    <Square size={12} />
                  </button>
                </div>
              {/if}
            </div>
          </div>

          <!-- PHP 8.3 -->
          <div class="flex items-center justify-between rounded-xl border border-border bg-secondary/10 p-4">
            <div class="flex items-center gap-3">
              <span class="flex h-9 w-9 items-center justify-center rounded-lg bg-indigo-500/10 text-indigo-400 text-sm font-bold">PHP</span>
              <div class="max-w-[150px] truncate">
                <p class="text-xs font-semibold text-foreground truncate" title={software ? software.php83 : "Loading..."}>
                  {software ? software.php83 : "Loading..."}
                </p>
                <p class="text-[10px] text-muted-foreground">FPM Service</p>
              </div>
            </div>
            <div class="flex items-center gap-2">
              <span class="h-2.5 w-2.5 rounded-full {software && software.php83 !== 'Not Installed' ? 'bg-emerald-500 animate-pulse' : 'bg-zinc-500'}" />
              {#if software && software.php83 !== 'Not Installed'}
                <div class="flex gap-1">
                  <button on:click={() => handleAction("php8.3", "restart")} class="p-1 hover:text-blue-500 transition-colors" title="Restart">
                    <RotateCcw size={12} />
                  </button>
                  <button on:click={() => handleAction("php8.3", "stop")} class="p-1 hover:text-rose-500 transition-colors" title="Stop">
                    <Square size={12} />
                  </button>
                </div>
              {/if}
            </div>
          </div>

          <!-- PHP 7.4 -->
          <div class="flex items-center justify-between rounded-xl border border-border bg-secondary/10 p-4">
            <div class="flex items-center gap-3">
              <span class="flex h-9 w-9 items-center justify-center rounded-lg bg-indigo-500/10 text-indigo-400 text-sm font-bold">PHP</span>
              <div class="max-w-[150px] truncate">
                <p class="text-xs font-semibold text-foreground truncate" title={software ? software.php74 : "Loading..."}>
                  {software ? software.php74 : "Loading..."}
                </p>
                <p class="text-[10px] text-muted-foreground">Legacy FPM</p>
              </div>
            </div>
            <div class="flex items-center gap-2">
              <span class="h-2.5 w-2.5 rounded-full {software && software.php74 !== 'Not Installed' ? 'bg-emerald-500 animate-pulse' : 'bg-zinc-500'}" />
              {#if software && software.php74 !== 'Not Installed'}
                <div class="flex gap-1">
                  <button on:click={() => handleAction("php7.4", "restart")} class="p-1 hover:text-blue-500 transition-colors" title="Restart">
                    <RotateCcw size={12} />
                  </button>
                  <button on:click={() => handleAction("php7.4", "stop")} class="p-1 hover:text-rose-500 transition-colors" title="Stop">
                    <Square size={12} />
                  </button>
                </div>
              {/if}
            </div>
          </div>

          <!-- MySQL/MariaDB -->
          <div class="flex items-center justify-between rounded-xl border border-border bg-secondary/10 p-4">
            <div class="flex items-center gap-3">
              <span class="flex h-9 w-9 items-center justify-center rounded-lg bg-amber-500/10 text-amber-500 text-sm font-bold">DB</span>
              <div class="max-w-[150px] truncate">
                <p class="text-xs font-semibold text-foreground truncate" title={software ? software.mysql : "Loading..."}>
                  {software ? software.mysql : "Loading..."}
                </p>
                <p class="text-[10px] text-muted-foreground">Database Server</p>
              </div>
            </div>
            <div class="flex items-center gap-2">
              <span class="h-2.5 w-2.5 rounded-full {software && software.mysql !== 'Not Installed' ? 'bg-emerald-500 animate-pulse' : 'bg-zinc-500'}" />
              {#if software && software.mysql !== 'Not Installed'}
                <div class="flex gap-1">
                  <button on:click={() => handleAction("mysql", "restart")} class="p-1 hover:text-blue-500 transition-colors" title="Restart">
                    <RotateCcw size={12} />
                  </button>
                  <button on:click={() => handleAction("mysql", "stop")} class="p-1 hover:text-rose-500 transition-colors" title="Stop">
                    <Square size={12} />
                  </button>
                </div>
              {/if}
            </div>
          </div>
        </div>
      </div>

      <!-- System Info Card -->
      <div class="rounded-2xl border border-border bg-card p-6 space-y-4">
        <h3 class="text-sm font-bold text-foreground">System Information</h3>
        <div class="grid grid-cols-2 gap-4 text-[11px] sm:text-xs">
          <div class="space-y-1">
            <span class="text-muted-foreground block text-[9px] uppercase font-semibold">Hostname</span>
            <span class="text-foreground font-mono font-medium truncate block" title={stats?.hostname ?? "--"}>{stats?.hostname ?? "--"}</span>
          </div>
          <div class="space-y-1">
            <span class="text-muted-foreground block text-[9px] uppercase font-semibold">OS Platform</span>
            <span class="text-foreground font-medium capitalize block">{stats?.platform ?? "--"} ({stats?.os ?? "--"})</span>
          </div>
          <div class="col-span-2 space-y-1">
            <span class="text-muted-foreground block text-[9px] uppercase font-semibold">CPU Model</span>
            <span class="text-foreground font-medium block truncate" title={stats?.cpu_model ?? "Unknown CPU"}>{stats?.cpu_model ?? "Unknown CPU"}</span>
          </div>
          <div class="space-y-1">
            <span class="text-muted-foreground block text-[9px] uppercase font-semibold">Kernel Version</span>
            <span class="text-foreground font-mono font-medium block truncate" title={stats?.kernel ?? "--"}>{stats?.kernel ?? "--"}</span>
          </div>
          <div class="space-y-1">
            <span class="text-muted-foreground block text-[9px] uppercase font-semibold">TCP Connections</span>
            <span class="text-foreground font-mono font-medium block">{stats?.connections ?? 0} active</span>
          </div>
          <div class="space-y-1 col-span-2">
            <span class="text-muted-foreground block text-[9px] uppercase font-semibold">VPS System Time</span>
            <span class="text-foreground font-mono font-medium block">
              {stats ? new Date(stats.timestamp * 1000).toLocaleString('vi-VN', { timeZoneName: 'short' }) : "--"}
            </span>
          </div>
        </div>
      </div>
    </div>

    <!-- Traffic Card (Right) -->
    <div class="rounded-2xl border border-border bg-card p-6 flex flex-col justify-between space-y-4">
      <div class="flex items-center justify-between">
        <div class="flex items-center gap-3 text-xs font-bold text-foreground">
          <span class="border-b-2 border-emerald-500 pb-1 cursor-pointer">Traffic & Disk IO</span>
          <span class="text-muted-foreground/60 cursor-not-allowed">Detailed Stats</span>
        </div>
        <select class="rounded border border-border bg-card px-2 py-0.5 text-[10px] text-foreground focus:outline-none focus:ring-1 focus:ring-emerald-500">
          <option>All Interfaces</option>
        </select>
      </div>

      <!-- Real-time network & disk speed metrics -->
      <div class="grid grid-cols-2 sm:grid-cols-4 gap-3 text-center p-3 bg-secondary/20 rounded-xl border border-border/50">
        <div>
          <p class="text-[9px] text-muted-foreground">● Net Upstream</p>
          <p class="text-xs font-bold text-emerald-500 tabular-nums mt-0.5">{formatSpeed(uploadSpeed)}</p>
        </div>
        <div>
          <p class="text-[9px] text-muted-foreground">● Net Downstream</p>
          <p class="text-xs font-bold text-blue-500 tabular-nums mt-0.5">{formatSpeed(downloadSpeed)}</p>
        </div>
        <div>
          <p class="text-[9px] text-muted-foreground">Disk Read</p>
          <p class="text-xs font-bold text-amber-500 tabular-nums mt-0.5">{formatSpeed(diskReadSpeed)}</p>
        </div>
        <div>
          <p class="text-[9px] text-muted-foreground">Disk Write</p>
          <p class="text-xs font-bold text-indigo-500 tabular-nums mt-0.5">{formatSpeed(diskWriteSpeed)}</p>
        </div>
        <div class="col-span-2 text-left border-t border-border/40 pt-2 flex items-center justify-between text-[9px] text-muted-foreground">
          <span>Net Sent: <strong>{stats ? formatBytes(stats.net_sent) : "0 GB"}</strong></span>
          <span>Recv: <strong>{stats ? formatBytes(stats.net_recv) : "0 GB"}</strong></span>
        </div>
        <div class="col-span-2 text-left border-t border-border/40 pt-2 flex items-center justify-between text-[9px] text-muted-foreground">
          <span>Disk Read: <strong>{stats ? formatBytes(stats.disk_read) : "0 GB"}</strong></span>
          <span>Write: <strong>{stats ? formatBytes(stats.disk_write) : "0 GB"}</strong></span>
        </div>
      </div>

      <!-- Native SVG Area Chart styled like aaPanel -->
      <div class="relative h-[120px] pt-2">
        <svg 
          viewBox="0 0 {width} {height}" 
          class="w-full h-full select-none overflow-visible"
          role="img"
          aria-label="Network Traffic History"
          on:mousemove={handleMouseMove}
          on:mouseleave={handleMouseLeave}
        >
          <defs>
            <linearGradient id="trafficFill" x1="0" y1="0" x2="0" y2="1">
              <stop offset="0%" stop-color="#10b981" stop-opacity="0.15" />
              <stop offset="100%" stop-color="#10b981" stop-opacity="0" />
            </linearGradient>
          </defs>
          
          <!-- Y grid lines -->
          {#each [0, 25, 50, 75, 100] as tick}
            {@const y = height - padding.bottom - (tick / 100) * (height - padding.top - padding.bottom)}
            <line x1={padding.left} y1={y} x2={width - padding.right} y2={y} stroke="hsl(var(--border))" stroke-width="0.5" stroke-dasharray="2 3" />
          {/each}

          <!-- X grid line (floor) -->
          <line x1={padding.left} y1={height - padding.bottom} x2={width - padding.right} y2={height - padding.bottom} stroke="hsl(var(--border))" stroke-width="1" />

          <!-- X labels -->
          {#if points.length > 0}
            {#each points.filter((_, idx) => idx % 15 === 0 || idx === points.length - 1) as p}
              <text x={p.x} y={height - padding.bottom + 15} fill="hsl(var(--muted-foreground))" class="text-[9px] font-mono" text-anchor="middle">{p.t}</text>
            {/each}
          {/if}

          <!-- Area and Line graph -->
          {#if points.length > 0}
            <path d={areaData} fill="url(#trafficFill)" />
            <path d={pathData} fill="none" stroke="#10b981" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" />
            
            {#if activeTooltip}
              <line x1={activeTooltip.x} y1={padding.top} x2={activeTooltip.x} y2={height - padding.bottom} stroke="hsl(var(--border))" stroke-width="0.8" />
              <circle cx={activeTooltip.x} cy={activeTooltip.y} r="4.5" fill="#10b981" stroke="white" stroke-width="1.5" />
            {/if}
          {/if}
        </svg>

        {#if activeTooltip}
          <div 
            class="absolute z-10 pointer-events-none rounded-lg border border-border bg-card px-2.5 py-1.5 text-[10px] shadow-sm transition-all duration-75"
            style="left: {tooltipX}px; top: {tooltipY - 45}px; transform: translate(-50%, -50%);"
          >
            <p class="text-[8px] font-mono text-muted-foreground">{activeTooltip.t}</p>
            <p class="font-semibold text-foreground text-[10px]">Load: <span class="text-emerald-500 tabular-nums">{activeTooltip.v.toFixed(1)}%</span></p>
          </div>
        {/if}
      </div>

      <div class="flex items-center justify-between text-[9px] text-muted-foreground">
        <span>Unit: KB/s</span>
        <span>© AcmaDash v3.0</span>
      </div>
    </div>
  </div>
</div>
