<script lang="ts">
  import { 
    RefreshCw, 
    Trash2, 
    Plus, 
    X, 
    Globe, 
    Shield, 
    ShieldCheck, 
    ShieldAlert, 
    Clock, 
    Database, 
    ArrowRight, 
    Loader2, 
    Star, 
    ChevronDown, 
    ChevronRight, 
    ExternalLink, 
    Search, 
    Activity,
    ArrowLeft,
    ArrowUpDown,
    Layers,
    Settings,
    Terminal
  } from "lucide-svelte"
  import type { DomainInfo, DomainDeleteState, DomainNoteState } from "./types"
  import { toast } from "../../lib/toast"
  import ConfirmModal from "../ConfirmModal.svelte"

  export let token: string | null = null
  export let domains: DomainInfo[] = []
  export let setDomainDelete: (value: DomainDeleteState) => void
  export let setDomainNote: (value: DomainNoteState) => void
  export let onScan: () => void
  export let scanning: boolean
  export let onRefresh: () => void
  export let onToggleStar: (domainName: string, currentStarred: boolean) => void
  export let onSelectDomain: (domain: DomainInfo) => void

  // Navigation & View state
  let selectedRootDomainName: string | null = null
  let rootDetailTab: "subdomains" | "config" | "stats" = "subdomains"

  // Sorting states for Root Domains Table
  let sortColumn: "domain" | "subdomains" | "status" | "requests" | "ssl" = "domain"
  let sortAsc: boolean = true

  function toggleSort(col: "domain" | "subdomains" | "status" | "requests" | "ssl") {
    if (sortColumn === col) {
      sortAsc = !sortAsc
    } else {
      sortColumn = col
      sortAsc = true
    }
  }

  // Sorting states for Subdomains Table
  let subSortColumn: "domain" | "code" | "requests" | "ssl" = "domain"
  let subSortAsc: boolean = true

  function toggleSubSort(col: "domain" | "code" | "requests" | "ssl") {
    if (subSortColumn === col) {
      subSortAsc = !subSortAsc
    } else {
      subSortColumn = col
      subSortAsc = true
    }
  }

  function openAddSubdomain(rootDom: string) {
    domainName = `.${rootDom}`
    showCreateModal = true
  }

  // SSL Management states
  let sslActionLoading = false
  let showSSLModal = false
  let selectedSSLDomain: DomainInfo | null = null
  let showIssueConfirm = false
  let domainToIssueSSL: DomainInfo | null = null

  async function handleIssueSSL(domainName: string) {
    if (!token) return
    sslActionLoading = true
    try {
      const response = await fetch("/api/ssl/issue", {
        method: "POST",
        headers: {
          "Content-Type": "application/json",
          Authorization: token
        },
        body: JSON.stringify({ domain: domainName })
      })
      const data = await response.json()
      if (response.ok) {
        toast.success("Thành công", `Đã kích hoạt SSL Let's Encrypt cho tên miền "${domainName}".`)
        onRefresh()
      } else {
        toast.error("Thất bại", data.error || "Không thể kích hoạt SSL.")
      }
    } catch {
      toast.error("Lỗi kết nối", "Không thể kết nối tới máy chủ.")
    } finally {
      sslActionLoading = false
      showIssueConfirm = false
      domainToIssueSSL = null
    }
  }

  async function handleRenewSSL(domainName: string) {
    if (!token) return
    sslActionLoading = true
    try {
      const response = await fetch("/api/ssl/renew", {
        method: "POST",
        headers: {
          "Content-Type": "application/json",
          Authorization: token
        },
        body: JSON.stringify({ domain: domainName })
      })
      const data = await response.json()
      if (response.ok) {
        toast.success("Thành công", `Đã gia hạn chứng chỉ SSL cho tên miền "${domainName}".`)
        onRefresh()
        if (selectedSSLDomain && selectedSSLDomain.domain === domainName) {
          selectedSSLDomain = { ...selectedSSLDomain, ssl_days: 90 }
        }
      } else {
        toast.error("Thất bại", data.error || "Gia hạn thất bại.")
      }
    } catch {
      toast.error("Lỗi kết nối", "Không thể kết nối tới máy chủ.")
    } finally {
      sslActionLoading = false
    }
  }

  function triggerSSLAction(domain: DomainInfo) {
    if (domain.ssl_active) {
      selectedSSLDomain = domain
      showSSLModal = true
    } else {
      domainToIssueSSL = domain
      showIssueConfirm = true
    }
  }

  function formatDate(dateStr: string | undefined) {
    if (!dateStr) return "-"
    const d = new Date(dateStr)
    return d.toLocaleDateString(undefined, { year: 'numeric', month: 'short', day: 'numeric' })
  }

  // Create website states
  let showCreateModal = false
  let createLoading = false
  let createError = ""
  let createSuccess = ""

  let domainName = ""
  let websiteType = "php" // "static", "php", "proxy"
  let phpVersion = "8.3"
  let proxyPass = "http://127.0.0.1:3000"
  let createDb = false
  let enableSSL = false

  async function handleCreateWebsite(e: Event) {
    e.preventDefault()
    createError = ""
    createSuccess = ""
    const domainClean = domainName.trim().toLowerCase()
    if (!domainClean) {
      createError = "Domain name cannot be empty"
      return
    }
    createLoading = true
    try {
      const response = await fetch("/api/domains/create", {
        method: "POST",
        headers: {
          "Content-Type": "application/json",
          Authorization: token || "",
        },
        body: JSON.stringify({
          domain: domainClean,
          type: websiteType,
          php_version: phpVersion,
          proxy_pass: proxyPass.trim(),
          create_db: createDb,
          ssl: enableSSL
        }),
      })
      const data = await response.json().catch(() => ({}))
      if (response.ok) {
        createSuccess = `Website ${domainClean} created successfully!`
        domainName = ""
        createDb = false
        enableSSL = false
        onRefresh()
        setTimeout(() => {
          showCreateModal = false
          createSuccess = ""
        }, 1500)
      } else {
        createError = data.error || "Failed to create website"
      }
    } catch {
      createError = "Connection error"
    } finally {
      createLoading = false
    }
  }

  // ─── Domain Grouping Logic ───────────────────────────────────────────────────

  interface DomainGroup {
    rootDomain: string
    subdomains: DomainInfo[]
    expanded: boolean
    totalSSL: number
    totalOnline: number
    totalOffline: number
    totalDailyRequests: number
  }

  /**
   * Extract the root domain (last 2 or 3 parts) from a FQDN.
   * Examples:
   *   "api.thuc.me"    → "thuc.me"
   *   "thuc.me"        → "thuc.me"
   *   "sub.igeara.com" → "igeara.com"
   *   "a.b.co.uk"      → "b.co.uk"  (simple 2-part TLD heuristic)
   */
  function extractRootDomain(fqdn: string): string {
    const parts = fqdn.split(".")
    if (parts.length <= 2) return fqdn
    // Check common 2-part TLDs (co.uk, com.vn, io.vn, etc.)
    const twoPartTLDs = ["co.uk", "com.au", "com.vn", "net.vn", "io.vn", "org.vn", "edu.vn", "gov.vn"]
    const lastTwo = parts.slice(-2).join(".")
    if (twoPartTLDs.includes(lastTwo)) {
      return parts.slice(-3).join(".")
    }
    return parts.slice(-2).join(".")
  }

  // Track expanded state per group key
  let expandedGroups: Set<string> = new Set()

  function toggleGroup(rootDomain: string) {
    if (expandedGroups.has(rootDomain)) {
      expandedGroups.delete(rootDomain)
    } else {
      expandedGroups.add(rootDomain)
    }
    expandedGroups = expandedGroups // trigger reactivity
  }

  let statusFilter = "ALL" // "ALL", "200", "3xx", "4xx", "5xx", "000"
  let searchQuery = ""

  $: totalDomainsCount = domains.length
  $: okDomainsCount = domains.filter(d => d.code === 200 || (!d.code && d.status === "online")).length
  $: redirectDomainsCount = domains.filter(d => d.code >= 300 && d.code < 400).length
  $: clientErrorDomainsCount = domains.filter(d => d.code >= 400 && d.code < 500).length
  $: serverErrorDomainsCount = domains.filter(d => d.code >= 500 && d.code < 600).length
  $: offlineDomainsCount = domains.filter(d => d.code === 0 || d.status === "offline").length
  $: okDomainsPercent = totalDomainsCount > 0 ? ((okDomainsCount / totalDomainsCount) * 100).toFixed(1) : "100"

  $: filteredDomains = domains.filter(d => {
    if (statusFilter === "200" && !(d.code === 200 || (!d.code && d.status === "online"))) return false
    if (statusFilter === "3xx" && !(d.code >= 300 && d.code < 400)) return false
    if (statusFilter === "4xx" && !(d.code >= 400 && d.code < 500)) return false
    if (statusFilter === "5xx" && !(d.code >= 500 && d.code < 600)) return false
    if (statusFilter === "000" && !(d.code === 0 || d.status === "offline")) return false
    if (searchQuery && !d.domain.toLowerCase().includes(searchQuery.toLowerCase())) return false
    return true
  })

  // Sort starred domains first, then by name
  $: sortedDomains = [...filteredDomains].sort((a, b) => {
    if (a.is_starred && !b.is_starred) return -1
    if (!a.is_starred && b.is_starred) return 1
    return a.domain.localeCompare(b.domain)
  })

  $: groupedDomains = (() => {
    const map = new Map<string, DomainGroup>()

    for (const d of sortedDomains) {
      const root = extractRootDomain(d.domain)
      if (!map.has(root)) {
        map.set(root, {
          rootDomain: root,
          subdomains: [],
          expanded: expandedGroups.has(root),
          totalSSL: 0,
          totalOnline: 0,
          totalOffline: 0,
          totalDailyRequests: 0,
        })
      }
      const group = map.get(root)!
      group.subdomains.push(d)
      if (d.ssl_active) group.totalSSL++
      if (d.status === "online") group.totalOnline++
      else if (d.status === "offline") group.totalOffline++
      group.totalDailyRequests += (d.daily_requests || 0)
      group.expanded = expandedGroups.has(root)
    }

    // Sort groups: starred groups first, then alphabetically
    return Array.from(map.values()).sort((a, b) => {
      const aHasStar = a.subdomains.some(d => d.is_starred)
      const bHasStar = b.subdomains.some(d => d.is_starred)
      if (aHasStar && !bHasStar) return -1
      if (!aHasStar && bHasStar) return 1
      return a.rootDomain.localeCompare(b.rootDomain)
    })
  })()

  // Sorted list for Root Domains Table
  $: sortedGroupedDomains = [...groupedDomains].sort((a, b) => {
    let result = 0
    if (sortColumn === "domain") {
      result = a.rootDomain.localeCompare(b.rootDomain)
    } else if (sortColumn === "subdomains") {
      result = a.subdomains.length - b.subdomains.length
    } else if (sortColumn === "status") {
      result = a.totalOnline - b.totalOnline
    } else if (sortColumn === "requests") {
      result = a.totalDailyRequests - b.totalDailyRequests
    } else if (sortColumn === "ssl") {
      result = a.totalSSL - b.totalSSL
    }
    return sortAsc ? result : -result
  })

  // Selected root domain group
  $: selectedRootGroup = selectedRootDomainName 
    ? (groupedDomains.find(g => g.rootDomain === selectedRootDomainName) || null)
    : null

  // Sorted subdomains for detail view
  $: sortedSubdomains = selectedRootGroup ? [...selectedRootGroup.subdomains].sort((a, b) => {
    let result = 0
    if (subSortColumn === "domain") {
      result = a.domain.localeCompare(b.domain)
    } else if (subSortColumn === "code") {
      result = (a.code || 0) - (b.code || 0)
    } else if (subSortColumn === "requests") {
      result = (a.daily_requests || 0) - (b.daily_requests || 0)
    } else if (subSortColumn === "ssl") {
      result = (a.ssl_active ? 1 : 0) - (b.ssl_active ? 1 : 0)
    }
    return subSortAsc ? result : -result
  }) : []
</script>

<div class="space-y-4">
  <!-- Header Controls -->
  <div class="flex flex-col sm:flex-row items-start sm:items-center justify-between gap-4">
    <div>
      <h2 class="text-lg font-medium text-foreground">Quản lý Website</h2>
      <p class="text-xs text-muted-foreground">
        {domains.length} domain · {groupedDomains.length} root domain · Cấu hình Nginx, PHP, Reverse Proxy và SSL
      </p>
    </div>

    <div class="flex items-center gap-2 w-full sm:w-auto">
      <button
        on:click={onScan}
        disabled={scanning}
        class="inline-flex h-9 items-center justify-center gap-2 rounded-lg border border-border bg-card px-4 text-xs font-medium text-muted-foreground hover:bg-secondary/40 hover:text-foreground disabled:opacity-50"
      >
        <RefreshCw size={14} class={scanning ? "animate-spin" : ""} />
        <span>{scanning ? "Đang quét..." : "Quét trạng thái"}</span>
      </button>

      <button
        on:click={() => showCreateModal = true}
        class="inline-flex h-9 items-center justify-center gap-2 rounded-lg bg-blue-600 px-4 text-xs font-medium text-white transition-colors hover:bg-blue-700 w-full sm:w-auto"
      >
        <Plus size={15} />
        <span>Thêm Website</span>
      </button>
    </div>
  </div>

  <!-- KPI Metrics Grid (6 cards based on dashboard.html) -->
  <div class="grid grid-cols-2 sm:grid-cols-3 lg:grid-cols-6 gap-3">
    <!-- Total Domains -->
    <button
      type="button"
      on:click={() => statusFilter = "ALL"}
      class="rounded-xl border {statusFilter === 'ALL' ? 'border-indigo-500 ring-1 ring-indigo-500/50 bg-indigo-500/5' : 'border-border bg-card'} p-3.5 text-left transition hover:border-indigo-500/50 cursor-pointer"
    >
      <div class="text-[10px] font-semibold text-muted-foreground uppercase tracking-wider mb-1">Tổng Domain</div>
      <div class="text-xl lg:text-2xl font-extrabold text-foreground font-mono">{totalDomainsCount}</div>
      <div class="text-[10px] text-muted-foreground mt-0.5">Tất cả website</div>
    </button>

    <!-- 200 OK -->
    <button
      type="button"
      on:click={() => statusFilter = "200"}
      class="rounded-xl border {statusFilter === '200' ? 'border-emerald-500 ring-1 ring-emerald-500/50 bg-emerald-500/10' : 'border-emerald-500/30 bg-card'} p-3.5 text-left transition hover:border-emerald-500/60 cursor-pointer"
    >
      <div class="text-[10px] font-semibold text-emerald-500 uppercase tracking-wider mb-1">200 OK</div>
      <div class="text-xl lg:text-2xl font-extrabold text-emerald-500 font-mono">{okDomainsCount}</div>
      <div class="text-[10px] text-emerald-500/80 mt-0.5">{okDomainsPercent}% tốt</div>
    </button>

    <!-- 3xx Redirect -->
    <button
      type="button"
      on:click={() => statusFilter = "3xx"}
      class="rounded-xl border {statusFilter === '3xx' ? 'border-sky-500 ring-1 ring-sky-500/50 bg-sky-500/10' : 'border-sky-500/30 bg-card'} p-3.5 text-left transition hover:border-sky-500/60 cursor-pointer"
    >
      <div class="text-[10px] font-semibold text-sky-500 uppercase tracking-wider mb-1">3xx Chuyển hướng</div>
      <div class="text-xl lg:text-2xl font-extrabold text-sky-500 font-mono">{redirectDomainsCount}</div>
      <div class="text-[10px] text-sky-500/80 mt-0.5">Redirect</div>
    </button>

    <!-- 4xx Client Error -->
    <button
      type="button"
      on:click={() => statusFilter = "4xx"}
      class="rounded-xl border {statusFilter === '4xx' ? 'border-amber-500 ring-1 ring-amber-500/50 bg-amber-500/10' : 'border-amber-500/30 bg-card'} p-3.5 text-left transition hover:border-amber-500/60 cursor-pointer"
    >
      <div class="text-[10px] font-semibold text-amber-500 uppercase tracking-wider mb-1">4xx Lỗi Khách</div>
      <div class="text-xl lg:text-2xl font-extrabold text-amber-500 font-mono">{clientErrorDomainsCount}</div>
      <div class="text-[10px] text-amber-500/80 mt-0.5">403/404</div>
    </button>

    <!-- 5xx Server Error -->
    <button
      type="button"
      on:click={() => statusFilter = "5xx"}
      class="rounded-xl border {statusFilter === '5xx' ? 'border-rose-500 ring-1 ring-rose-500/50 bg-rose-500/10' : 'border-rose-500/30 bg-card'} p-3.5 text-left transition hover:border-rose-500/60 cursor-pointer"
    >
      <div class="text-[10px] font-semibold text-rose-500 uppercase tracking-wider mb-1">5xx Lỗi Server</div>
      <div class="text-xl lg:text-2xl font-extrabold text-rose-500 font-mono">{serverErrorDomainsCount}</div>
      <div class="text-[10px] text-rose-500/80 mt-0.5">{serverErrorDomainsCount === 0 ? "Không có lỗi 500" : "Lỗi server"}</div>
    </button>

    <!-- 000 Unreachable -->
    <button
      type="button"
      on:click={() => statusFilter = "000"}
      class="rounded-xl border {statusFilter === '000' ? 'border-zinc-500 ring-1 ring-zinc-500/50 bg-zinc-500/10' : 'border-border bg-card'} p-3.5 text-left transition hover:border-border/80 cursor-pointer"
    >
      <div class="text-[10px] font-semibold text-muted-foreground uppercase tracking-wider mb-1">000 Chưa kết nối</div>
      <div class="text-xl lg:text-2xl font-extrabold text-foreground font-mono">{offlineDomainsCount}</div>
      <div class="text-[10px] text-muted-foreground mt-0.5">Chưa trỏ DNS/Offline</div>
    </button>
  </div>

  <!-- Search & Filter Bar -->
  <div class="flex flex-col sm:flex-row items-stretch sm:items-center justify-between gap-3 p-3 rounded-xl bg-card border border-border">
    <div class="relative flex-1">
      <Search size={14} class="absolute left-3 top-1/2 -translate-y-1/2 text-muted-foreground pointer-events-none" />
      <input
        type="text"
        bind:value={searchQuery}
        placeholder="Tìm kiếm domain (ví dụ: thuc.me, igeara.com)..."
        class="w-full pl-9 pr-8 py-1.5 rounded-lg bg-secondary/30 border border-border/80 text-xs text-foreground placeholder-muted-foreground focus:outline-none focus:ring-1 focus:ring-primary font-mono"
      />
      {#if searchQuery}
        <button
          type="button"
          on:click={() => searchQuery = ""}
          class="absolute right-2.5 top-1/2 -translate-y-1/2 text-muted-foreground hover:text-foreground text-xs"
        >
          <X size={13} />
        </button>
      {/if}
    </div>

    <!-- Filter Buttons -->
    <div class="flex flex-wrap items-center gap-1.5 text-xs">
      <button
        type="button"
        on:click={() => statusFilter = "ALL"}
        class="px-2.5 py-1 rounded-lg font-medium transition {statusFilter === 'ALL' ? 'bg-primary text-primary-foreground font-semibold' : 'bg-secondary/40 text-muted-foreground hover:bg-secondary/70 hover:text-foreground'}"
      >
        Tất cả ({totalDomainsCount})
      </button>
      <button
        type="button"
        on:click={() => statusFilter = "200"}
        class="px-2.5 py-1 rounded-lg font-medium transition {statusFilter === '200' ? 'bg-emerald-600 text-white font-semibold' : 'bg-emerald-500/10 text-emerald-500 hover:bg-emerald-500/20'}"
      >
        200 OK ({okDomainsCount})
      </button>
      <button
        type="button"
        on:click={() => statusFilter = "3xx"}
        class="px-2.5 py-1 rounded-lg font-medium transition {statusFilter === '3xx' ? 'bg-sky-600 text-white font-semibold' : 'bg-sky-500/10 text-sky-400 hover:bg-sky-500/20'}"
      >
        3xx ({redirectDomainsCount})
      </button>
      <button
        type="button"
        on:click={() => statusFilter = "4xx"}
        class="px-2.5 py-1 rounded-lg font-medium transition {statusFilter === '4xx' ? 'bg-amber-600 text-white font-semibold' : 'bg-amber-500/10 text-amber-400 hover:bg-amber-500/20'}"
      >
        4xx ({clientErrorDomainsCount})
      </button>
      <button
        type="button"
        on:click={() => statusFilter = "5xx"}
        class="px-2.5 py-1 rounded-lg font-medium transition {statusFilter === '5xx' ? 'bg-rose-600 text-white font-semibold' : 'bg-rose-500/10 text-rose-400 hover:bg-rose-500/20'}"
      >
        5xx ({serverErrorDomainsCount})
      </button>
      <button
        type="button"
        on:click={() => statusFilter = "000"}
        class="px-2.5 py-1 rounded-lg font-medium transition {statusFilter === '000' ? 'bg-zinc-700 text-white font-semibold' : 'bg-secondary/40 text-muted-foreground hover:bg-secondary/70'}"
      >
        000 ({offlineDomainsCount})
      </button>
    </div>
  </div>

  <!-- Main View: Detail View vs Root Domains Table -->
  {#if selectedRootGroup}
    <!-- PAGE MỚI: CHI TIẾT ROOT DOMAIN -->
    <div class="space-y-5">
      <!-- Breadcrumb & Header -->
      <div class="flex flex-col sm:flex-row sm:items-center justify-between gap-4 pb-4 border-b border-border">
        <div class="flex items-center gap-3">
          <button
            type="button"
            on:click={() => selectedRootDomainName = null}
            class="inline-flex h-9 w-9 items-center justify-center rounded-lg border border-border bg-card text-muted-foreground hover:bg-secondary hover:text-foreground transition-all shadow-xs cursor-pointer"
            title="Quay lại danh sách Website"
          >
            <ArrowLeft size={16} />
          </button>
          <div>
            <div class="flex items-center gap-2 text-xs text-muted-foreground">
              <button type="button" on:click={() => selectedRootDomainName = null} class="hover:text-foreground transition cursor-pointer">Website</button>
              <span>/</span>
              <span>Chi tiết tên miền</span>
              <span>/</span>
              <span class="font-medium text-foreground">{selectedRootGroup.rootDomain}</span>
            </div>
            <h2 class="text-xl font-bold text-foreground flex items-center gap-2 mt-0.5 font-sans">
              <Globe size={18} class="text-primary" />
              <span>{selectedRootGroup.rootDomain}</span>
            </h2>
          </div>
        </div>

        <!-- Quick Actions for this domain -->
        <div class="flex flex-wrap items-center gap-2">
          <button
            type="button"
            on:click={() => openAddSubdomain(selectedRootGroup.rootDomain)}
            class="inline-flex h-9 items-center gap-1.5 px-3.5 rounded-lg bg-blue-600 hover:bg-blue-700 text-white text-xs font-medium transition-colors shadow-xs cursor-pointer"
          >
            <Plus size={14} />
            <span>Thêm Subdomain</span>
          </button>

          <a
            href={`https://${selectedRootGroup.rootDomain}`}
            target="_blank"
            rel="noreferrer"
            class="inline-flex h-9 items-center gap-1.5 px-3 rounded-lg border border-border bg-card hover:bg-secondary text-foreground text-xs font-medium transition-colors shadow-xs"
          >
            <ExternalLink size={13} />
            <span>Mở Website</span>
          </a>

          <button
            type="button"
            on:click={onScan}
            disabled={scanning}
            class="inline-flex h-9 items-center gap-1.5 px-3 rounded-lg border border-border bg-card hover:bg-secondary text-muted-foreground hover:text-foreground text-xs font-medium transition-colors shadow-xs cursor-pointer"
          >
            <RefreshCw size={13} class={scanning ? "animate-spin" : ""} />
            <span>{scanning ? "Đang quét..." : "Quét lại"}</span>
          </button>
        </div>
      </div>

      <!-- Domain Summary KPIs -->
      <div class="grid grid-cols-2 sm:grid-cols-4 gap-3">
        <div class="p-3.5 rounded-xl border border-border bg-card">
          <div class="text-[10px] font-semibold text-muted-foreground uppercase tracking-wider">Tổng Subdomain</div>
          <div class="text-xl font-bold font-mono text-foreground mt-0.5">{selectedRootGroup.subdomains.length}</div>
        </div>
        <div class="p-3.5 rounded-xl border border-emerald-500/20 bg-card">
          <div class="text-[10px] font-semibold text-emerald-500 uppercase tracking-wider">Hoạt Động Tốt</div>
          <div class="text-xl font-bold font-mono text-emerald-500 mt-0.5">{selectedRootGroup.totalOnline}</div>
        </div>
        <div class="p-3.5 rounded-xl border border-sky-500/20 bg-card">
          <div class="text-[10px] font-semibold text-cyan-400 uppercase tracking-wider">Truy Cập Hôm Nay</div>
          <div class="text-xl font-bold font-mono text-cyan-400 mt-0.5">{selectedRootGroup.totalDailyRequests.toLocaleString()}</div>
        </div>
        <div class="p-3.5 rounded-xl border border-border bg-card">
          <div class="text-[10px] font-semibold text-muted-foreground uppercase tracking-wider">Chứng Chỉ SSL</div>
          <div class="text-xl font-bold font-mono text-foreground mt-0.5">{selectedRootGroup.totalSSL} / {selectedRootGroup.subdomains.length}</div>
        </div>
      </div>

      <!-- Navigation Tabs for Root Domain -->
      <div class="flex border-b border-border bg-card rounded-xl p-1 border shadow-xs gap-1">
        <button
          type="button"
          on:click={() => rootDetailTab = "subdomains"}
          class="flex items-center gap-2 rounded-lg px-4 py-2 text-xs font-medium transition-all cursor-pointer {rootDetailTab === 'subdomains' ? 'bg-primary/10 text-primary font-semibold' : 'text-muted-foreground hover:bg-secondary/50 hover:text-foreground'}"
        >
          <Layers size={14} />
          <span>Danh sách Subdomain ({selectedRootGroup.subdomains.length})</span>
        </button>
        <button
          type="button"
          on:click={() => rootDetailTab = "config"}
          class="flex items-center gap-2 rounded-lg px-4 py-2 text-xs font-medium transition-all cursor-pointer {rootDetailTab === 'config' ? 'bg-primary/10 text-primary font-semibold' : 'text-muted-foreground hover:bg-secondary/50 hover:text-foreground'}"
        >
          <Settings size={14} />
          <span>Cấu hình Domain</span>
        </button>
        <button
          type="button"
          on:click={() => rootDetailTab = "stats"}
          class="flex items-center gap-2 rounded-lg px-4 py-2 text-xs font-medium transition-all cursor-pointer {rootDetailTab === 'stats' ? 'bg-primary/10 text-primary font-semibold' : 'text-muted-foreground hover:bg-secondary/50 hover:text-foreground'}"
        >
          <Activity size={14} />
          <span>Thống kê & Giám sát</span>
        </button>
      </div>

      <!-- Tab 1: Danh Sách Subdomain Dạng Bảng -->
      {#if rootDetailTab === "subdomains"}
        <div class="rounded-2xl border border-border bg-card overflow-hidden shadow-xs">
          <div class="overflow-x-auto">
            <table class="w-full text-left text-xs border-collapse">
              <thead>
                <tr class="border-b border-border bg-secondary/30 text-muted-foreground font-semibold text-[11px] uppercase tracking-wider select-none">
                  <th class="py-3 px-4 cursor-pointer hover:text-foreground transition" on:click={() => toggleSubSort("domain")}>
                    <div class="flex items-center gap-1.5">
                      <span>Subdomain</span>
                      {#if subSortColumn === "domain"}<span class="text-primary">{subSortAsc ? "▲" : "▼"}</span>{:else}<ArrowUpDown size={11} class="opacity-40" />{/if}
                    </div>
                  </th>
                  <th class="py-3 px-4 cursor-pointer hover:text-foreground transition text-center" on:click={() => toggleSubSort("code")}>
                    <div class="flex items-center justify-center gap-1.5">
                      <span>Mã HTTP / Trạng Thái</span>
                      {#if subSortColumn === "code"}<span class="text-primary">{subSortAsc ? "▲" : "▼"}</span>{:else}<ArrowUpDown size={11} class="opacity-40" />{/if}
                    </div>
                  </th>
                  <th class="py-3 px-4 cursor-pointer hover:text-foreground transition text-right" on:click={() => toggleSubSort("requests")}>
                    <div class="flex items-center justify-end gap-1.5">
                      <span>Truy Cập Hôm Nay</span>
                      {#if subSortColumn === "requests"}<span class="text-primary">{subSortAsc ? "▲" : "▼"}</span>{:else}<ArrowUpDown size={11} class="opacity-40" />{/if}
                    </div>
                  </th>
                  <th class="py-3 px-4 text-center">Chứng Chỉ SSL</th>
                  <th class="py-3 px-4">Ghi Chú</th>
                  <th class="py-3 px-4 text-right">Thao Tác</th>
                </tr>
              </thead>
              <tbody class="divide-y divide-border/60">
                {#each sortedSubdomains as domain (domain.domain)}
                  <tr class="hover:bg-secondary/15 transition-colors group">
                    <!-- Subdomain name -->
                    <td class="py-3 px-4">
                      <div class="flex items-center gap-2">
                        <button
                          type="button"
                          on:click={() => onToggleStar(domain.domain, !!domain.is_starred)}
                          class="focus:outline-none transition-transform hover:scale-110 cursor-pointer"
                          title={domain.is_starred ? "Bỏ nổi bật" : "Đánh dấu nổi bật"}
                        >
                          {#if domain.is_starred}
                            <Star size={13} class="text-amber-400 fill-amber-400" />
                          {:else}
                            <Star size={13} class="text-muted-foreground/30 hover:text-amber-400" />
                          {/if}
                        </button>

                        <button
                          type="button"
                          on:click={() => onSelectDomain(domain)}
                          class="font-mono font-semibold text-foreground hover:text-primary transition-colors text-left truncate cursor-pointer"
                          title="Bấm để mở chi tiết subdomain"
                        >
                          {domain.domain}
                        </button>

                        {#if domain.domain === selectedRootGroup.rootDomain}
                          <span class="px-1.5 py-0.5 rounded text-[9px] font-bold bg-blue-500/10 text-blue-400 border border-blue-500/20">ROOT</span>
                        {/if}
                      </div>
                    </td>

                    <!-- HTTP Status Badge -->
                    <td class="py-3 px-4 text-center">
                      {#if domain.code === 200 || (!domain.code && domain.status === 'online')}
                        <span class="inline-flex items-center gap-1 px-2.5 py-0.5 rounded-md text-[10px] font-bold bg-emerald-500/10 text-emerald-500 border border-emerald-500/20 font-mono">
                          <span class="w-1.5 h-1.5 rounded-full bg-emerald-500"></span> 200 OK
                        </span>
                      {:else if domain.code >= 300 && domain.code < 400}
                        <span class="inline-flex items-center gap-1 px-2.5 py-0.5 rounded-md text-[10px] font-bold bg-sky-500/10 text-sky-400 border border-sky-500/20 font-mono">
                          <span class="w-1.5 h-1.5 rounded-full bg-sky-400"></span> {domain.code} Redirect
                        </span>
                      {:else if domain.code >= 400 && domain.code < 500}
                        <span class="inline-flex items-center gap-1 px-2.5 py-0.5 rounded-md text-[10px] font-bold bg-amber-500/10 text-amber-400 border border-amber-500/20 font-mono">
                          <span class="w-1.5 h-1.5 rounded-full bg-amber-400"></span> {domain.code} Lỗi Khách
                        </span>
                      {:else if domain.code >= 500}
                        <span class="inline-flex items-center gap-1 px-2.5 py-0.5 rounded-md text-[10px] font-bold bg-rose-500/20 text-rose-400 border border-rose-500/40 font-mono animate-pulse">
                          <span class="w-1.5 h-1.5 rounded-full bg-rose-400"></span> {domain.code} Lỗi Server
                        </span>
                      {:else}
                        <span class="inline-flex items-center gap-1 px-2.5 py-0.5 rounded-md text-[10px] font-bold bg-zinc-500/10 text-zinc-400 border border-zinc-500/20 font-mono">
                          <span class="w-1.5 h-1.5 rounded-full bg-zinc-400"></span> {domain.code || "000"} Offline
                        </span>
                      {/if}
                    </td>

                    <!-- Requests -->
                    <td class="py-3 px-4 text-right font-mono">
                      <div class="font-semibold text-foreground">{(domain.daily_requests || 0).toLocaleString()} <span class="text-[10px] text-muted-foreground font-normal">/ngày</span></div>
                      <div class="text-[10px] text-muted-foreground">{(domain.requests || 0).toLocaleString()} tổng</div>
                    </td>

                    <!-- SSL -->
                    <td class="py-3 px-4 text-center">
                      {#if domain.ssl_active}
                        <button
                          type="button"
                          on:click={() => triggerSSLAction(domain)}
                          class="inline-flex items-center gap-1 text-emerald-500 hover:text-emerald-400 transition cursor-pointer"
                          title="Xem chi tiết hoặc gia hạn SSL"
                        >
                          <ShieldCheck size={13} />
                          <span class="font-mono text-xs">{domain.ssl_days}d</span>
                        </button>
                      {:else}
                        <button
                          type="button"
                          on:click={() => triggerSSLAction(domain)}
                          class="inline-flex items-center gap-1 text-amber-500 hover:text-amber-400 transition cursor-pointer"
                          title="Kích hoạt SSL"
                        >
                          <ShieldAlert size={13} />
                          <span class="text-[11px] underline">No SSL</span>
                        </button>
                      {/if}
                    </td>

                    <!-- Note -->
                    <td class="py-3 px-4 text-muted-foreground max-w-xs truncate" title={domain.note || ""}>
                      {domain.note || "-"}
                    </td>

                    <!-- Actions: NÚT CHI TIẾT MỞ PAGE CHI TIẾT SUBDOMAIN -->
                    <td class="py-3 px-4 text-right">
                      <div class="flex items-center justify-end gap-1.5">
                        <button
                          type="button"
                          on:click={() => onSelectDomain(domain)}
                          class="px-2.5 py-1 rounded-md bg-primary/10 hover:bg-primary hover:text-primary-foreground text-primary text-xs font-semibold transition cursor-pointer"
                          title="Mở trang chi tiết cấu hình subdomain này"
                        >
                          Chi tiết
                        </button>

                        <a
                          href={`https://${domain.domain}`}
                          target="_blank"
                          rel="noreferrer"
                          class="p-1.5 rounded-md hover:bg-secondary text-blue-400 transition"
                          title="Truy cập website"
                        >
                          <ExternalLink size={13} />
                        </a>

                        <button
                          type="button"
                          on:click={() => setDomainNote({ domain: domain.domain, note: domain.note || "" })}
                          class="p-1.5 rounded-md hover:bg-secondary text-muted-foreground hover:text-foreground transition text-xs cursor-pointer"
                          title="Sửa ghi chú"
                        >
                          Ghi chú
                        </button>

                        <button
                          type="button"
                          on:click={() => setDomainDelete({ domain: domain.domain, deleteDb: false, deleteRoot: false })}
                          class="p-1.5 rounded-md hover:bg-rose-500/10 text-rose-400 transition cursor-pointer"
                          title="Xóa subdomain"
                        >
                          <Trash2 size={13} />
                        </button>
                      </div>
                    </td>
                  </tr>
                {/each}
              </tbody>
            </table>
          </div>
        </div>
      {:else if rootDetailTab === "config"}
        <!-- Tab 2: Cấu hình Domain -->
        <div class="grid grid-cols-1 md:grid-cols-2 gap-6">
          <div class="rounded-2xl border border-border bg-card p-5 space-y-4">
            <h3 class="text-sm font-bold text-foreground flex items-center gap-2">
              <Settings size={16} class="text-primary" />
              <span>Thông Tin Tên Miền Gốc</span>
            </h3>

            <div class="space-y-3 text-xs">
              <div class="flex justify-between py-2 border-b border-border/60">
                <span class="text-muted-foreground">Tên miền chính:</span>
                <span class="font-mono font-bold text-foreground">{selectedRootGroup.rootDomain}</span>
              </div>
              <div class="flex justify-between py-2 border-b border-border/60">
                <span class="text-muted-foreground">Số lượng subdomain:</span>
                <span class="font-bold text-foreground">{selectedRootGroup.subdomains.length} website</span>
              </div>
              <div class="flex justify-between py-2 border-b border-border/60">
                <span class="text-muted-foreground">Thư mục gốc web root:</span>
                <span class="font-mono text-foreground">/home/{selectedRootGroup.rootDomain}</span>
              </div>
              <div class="flex justify-between py-2 border-b border-border/60">
                <span class="text-muted-foreground">Trạng thái SSL:</span>
                <span class="text-emerald-500 font-semibold">{selectedRootGroup.totalSSL} / {selectedRootGroup.subdomains.length} đã kích hoạt</span>
              </div>
            </div>

            <div class="pt-2">
              <button
                type="button"
                on:click={() => openAddSubdomain(selectedRootGroup.rootDomain)}
                class="w-full py-2 px-3 rounded-lg bg-blue-600 hover:bg-blue-700 text-white text-xs font-medium transition cursor-pointer"
              >
                + Thêm Subdomain Cho Domain Này
              </button>
            </div>
          </div>

          <div class="rounded-2xl border border-border bg-card p-5 space-y-4">
            <h3 class="text-sm font-bold text-foreground flex items-center gap-2">
              <Terminal size={16} class="text-primary" />
              <span>Vhost Nginx Liên Quan ({selectedRootGroup.subdomains.length})</span>
            </h3>

            <div class="space-y-2 max-h-60 overflow-y-auto pr-1">
              {#each selectedRootGroup.subdomains as sub}
                <div class="p-2.5 rounded-xl bg-secondary/20 border border-border/60 flex items-center justify-between text-xs font-mono">
                  <span class="text-foreground truncate">{sub.domain}.conf</span>
                  <button
                    type="button"
                    on:click={() => onSelectDomain(sub)}
                    class="text-indigo-400 hover:text-indigo-300 text-[11px] underline cursor-pointer"
                  >
                    Sửa vhost
                  </button>
                </div>
              {/each}
            </div>
          </div>
        </div>
      {:else if rootDetailTab === "stats"}
        <!-- Tab 3: Thống Kê & Giám Sát -->
        <div class="rounded-2xl border border-border bg-card p-6 space-y-4">
          <h3 class="text-sm font-bold text-foreground flex items-center gap-2">
            <Activity size={16} class="text-cyan-400" />
            <span>Phân Bố Lưu Lượng & Sức Khỏe Tên Miền</span>
          </h3>

          <div class="grid grid-cols-1 sm:grid-cols-3 gap-4 pt-2">
            <div class="p-4 rounded-xl bg-secondary/20 border border-border/60 text-center">
              <div class="text-xs text-muted-foreground">Truy Cập Hôm Nay</div>
              <div class="text-2xl font-bold font-mono text-cyan-400 mt-1">{selectedRootGroup.totalDailyRequests.toLocaleString()}</div>
              <div class="text-[10px] text-muted-foreground mt-0.5">lượt truy cập</div>
            </div>
            <div class="p-4 rounded-xl bg-secondary/20 border border-border/60 text-center">
              <div class="text-xs text-muted-foreground">Tỷ Lệ Online</div>
              <div class="text-2xl font-bold font-mono text-emerald-500 mt-1">
                {selectedRootGroup.subdomains.length > 0 ? ((selectedRootGroup.totalOnline / selectedRootGroup.subdomains.length) * 100).toFixed(0) : 100}%
              </div>
              <div class="text-[10px] text-muted-foreground mt-0.5">{selectedRootGroup.totalOnline}/{selectedRootGroup.subdomains.length} online</div>
            </div>
            <div class="p-4 rounded-xl bg-secondary/20 border border-border/60 text-center">
              <div class="text-xs text-muted-foreground">Tỷ Lệ SSL</div>
              <div class="text-2xl font-bold font-mono text-indigo-400 mt-1">
                {selectedRootGroup.subdomains.length > 0 ? ((selectedRootGroup.totalSSL / selectedRootGroup.subdomains.length) * 100).toFixed(0) : 100}%
              </div>
              <div class="text-[10px] text-muted-foreground mt-0.5">{selectedRootGroup.totalSSL}/{selectedRootGroup.subdomains.length} có chứng chỉ</div>
            </div>
          </div>
        </div>
      {/if}
    </div>

  {:else}
    <!-- BẢNG DANH SÁCH DOMAIN CHÍNH (ROOT DOMAINS TABLE SẮP XẾP ĐƯỢC) -->
    {#if domains.length === 0}
      <div class="rounded-xl border border-border bg-card px-6 py-12 text-center text-sm text-muted-foreground">
        Chưa có website nào được thêm. Bấm "Thêm Website" để bắt đầu.
      </div>
    {:else}
      <div class="rounded-2xl border border-border bg-card overflow-hidden shadow-xs">
        <div class="overflow-x-auto">
          <table class="w-full text-left text-xs border-collapse">
            <thead>
              <tr class="border-b border-border bg-secondary/30 text-muted-foreground font-semibold text-[11px] uppercase tracking-wider select-none">
                <th class="py-3 px-4 cursor-pointer hover:text-foreground transition" on:click={() => toggleSort("domain")}>
                  <div class="flex items-center gap-1.5">
                    <span>Tên Miền Gốc (Root Domain)</span>
                    {#if sortColumn === "domain"}
                      <span class="text-primary">{sortAsc ? "▲" : "▼"}</span>
                    {:else}
                      <ArrowUpDown size={11} class="opacity-40" />
                    {/if}
                  </div>
                </th>
                <th class="py-3 px-4 cursor-pointer hover:text-foreground transition text-center" on:click={() => toggleSort("subdomains")}>
                  <div class="flex items-center justify-center gap-1.5">
                    <span>Số Subdomain</span>
                    {#if sortColumn === "subdomains"}
                      <span class="text-primary">{sortAsc ? "▲" : "▼"}</span>
                    {:else}
                      <ArrowUpDown size={11} class="opacity-40" />
                    {/if}
                  </div>
                </th>
                <th class="py-3 px-4 cursor-pointer hover:text-foreground transition text-center" on:click={() => toggleSort("status")}>
                  <div class="flex items-center justify-center gap-1.5">
                    <span>Trạng Thái</span>
                    {#if sortColumn === "status"}
                      <span class="text-primary">{sortAsc ? "▲" : "▼"}</span>
                    {:else}
                      <ArrowUpDown size={11} class="opacity-40" />
                    {/if}
                  </div>
                </th>
                <th class="py-3 px-4 cursor-pointer hover:text-foreground transition text-right" on:click={() => toggleSort("requests")}>
                  <div class="flex items-center justify-end gap-1.5">
                    <span>Truy Cập Hôm Nay</span>
                    {#if sortColumn === "requests"}
                      <span class="text-primary">{sortAsc ? "▲" : "▼"}</span>
                    {:else}
                      <ArrowUpDown size={11} class="opacity-40" />
                    {/if}
                  </div>
                </th>
                <th class="py-3 px-4 cursor-pointer hover:text-foreground transition text-center" on:click={() => toggleSort("ssl")}>
                  <div class="flex items-center justify-center gap-1.5">
                    <span>Chứng Chỉ SSL</span>
                    {#if sortColumn === "ssl"}
                      <span class="text-primary">{sortAsc ? "▲" : "▼"}</span>
                    {:else}
                      <ArrowUpDown size={11} class="opacity-40" />
                    {/if}
                  </div>
                </th>
                <th class="py-3 px-4 text-right">
                  <span>Thao Tác</span>
                </th>
              </tr>
            </thead>
            <tbody class="divide-y divide-border/60">
              {#if sortedGroupedDomains.length === 0}
                <tr>
                  <td colspan="6" class="py-12 text-center text-muted-foreground text-xs">
                    Không tìm thấy tên miền nào khớp với tìm kiếm hoặc bộ lọc.
                  </td>
                </tr>
              {:else}
                {#each sortedGroupedDomains as group (group.rootDomain)}
                  <tr class="hover:bg-secondary/15 transition-colors group">
                    <!-- Cột 1: Tên domain gốc -->
                    <td class="py-3 px-4 font-sans">
                      <div class="flex items-center gap-2.5">
                        <Globe size={15} class="text-blue-400 shrink-0" />
                        <button
                          type="button"
                          on:click={() => {
                            selectedRootDomainName = group.rootDomain
                            rootDetailTab = "subdomains"
                          }}
                          class="font-semibold text-foreground hover:text-primary transition-colors text-left font-mono truncate max-w-xs cursor-pointer"
                          title="Xem chi tiết domain này"
                        >
                          {group.rootDomain}
                        </button>
                        {#if group.subdomains.some(d => d.is_starred)}
                          <Star size={12} class="text-amber-400 fill-amber-400 shrink-0" />
                        {/if}
                      </div>
                    </td>

                    <!-- Cột 2: Số lượng subdomains -->
                    <td class="py-3 px-4 text-center font-mono">
                      <span class="inline-flex items-center px-2 py-0.5 rounded-full text-xs font-semibold bg-secondary/70 text-foreground border border-border/80">
                        {group.subdomains.length} site{group.subdomains.length > 1 ? 's' : ''}
                      </span>
                    </td>

                    <!-- Cột 3: Trạng thái (Online/Offline) -->
                    <td class="py-3 px-4 text-center">
                      <div class="inline-flex items-center gap-2">
                        {#if group.totalOnline > 0}
                          <span class="inline-flex items-center gap-1 text-[11px] font-medium text-emerald-500 bg-emerald-500/10 px-2 py-0.5 rounded-md border border-emerald-500/20">
                            <span class="w-1.5 h-1.5 rounded-full bg-emerald-500"></span>
                            {group.totalOnline} Online
                          </span>
                        {/if}
                        {#if group.totalOffline > 0}
                          <span class="inline-flex items-center gap-1 text-[11px] font-medium text-rose-400 bg-rose-500/10 px-2 py-0.5 rounded-md border border-rose-500/20">
                            <span class="w-1.5 h-1.5 rounded-full bg-rose-500"></span>
                            {group.totalOffline} Offline
                          </span>
                        {/if}
                      </div>
                    </td>

                    <!-- Cột 4: Lượt truy cập hôm nay -->
                    <td class="py-3 px-4 text-right font-mono">
                      <span class="inline-flex items-center gap-1 text-xs font-semibold text-cyan-400">
                        <Activity size={12} />
                        {group.totalDailyRequests.toLocaleString()}
                        <span class="text-[10px] text-muted-foreground font-normal">/ngày</span>
                      </span>
                    </td>

                    <!-- Cột 5: Chứng chỉ SSL -->
                    <td class="py-3 px-4 text-center">
                      {#if group.totalSSL === group.subdomains.length}
                        <span class="inline-flex items-center gap-1 text-[11px] font-medium text-emerald-500 bg-emerald-500/10 px-2.5 py-0.5 rounded-full border border-emerald-500/20">
                          <ShieldCheck size={12} />
                          <span>Đầy đủ ({group.totalSSL}/{group.subdomains.length})</span>
                        </span>
                      {:else if group.totalSSL > 0}
                        <span class="inline-flex items-center gap-1 text-[11px] font-medium text-amber-400 bg-amber-500/10 px-2.5 py-0.5 rounded-full border border-amber-500/20">
                          <ShieldAlert size={12} />
                          <span>{group.totalSSL}/{group.subdomains.length} SSL</span>
                        </span>
                      {:else}
                        <span class="inline-flex items-center gap-1 text-[11px] font-medium text-zinc-400 bg-zinc-500/10 px-2.5 py-0.5 rounded-full border border-zinc-500/20">
                          <Shield size={12} />
                          <span>Chưa có SSL</span>
                        </span>
                      {/if}
                    </td>

                    <!-- Cột 6: Thao tác -->
                    <td class="py-3 px-4 text-right">
                      <div class="flex items-center justify-end gap-2">
                        <button
                          type="button"
                          on:click={() => {
                            selectedRootDomainName = group.rootDomain
                            rootDetailTab = "subdomains"
                          }}
                          class="inline-flex items-center gap-1 px-3 py-1 rounded-lg bg-primary/10 hover:bg-primary hover:text-primary-foreground text-primary text-xs font-semibold transition-all shadow-xs cursor-pointer"
                          title="Xem chi tiết tên miền này"
                        >
                          <span>Chi tiết</span>
                          <ChevronRight size={13} />
                        </button>

                        <a
                          href={`https://${group.rootDomain}`}
                          target="_blank"
                          rel="noreferrer"
                          class="inline-flex h-7 w-7 items-center justify-center rounded-lg border border-border bg-card text-muted-foreground hover:bg-secondary hover:text-foreground transition-colors"
                          title="Truy cập website"
                        >
                          <ExternalLink size={13} />
                        </a>
                      </div>
                    </td>
                  </tr>
                {/each}
              {/if}
            </tbody>
          </table>
        </div>
        
        <div class="px-4 py-3 border-t border-border bg-secondary/10 flex items-center justify-between text-xs text-muted-foreground">
          <span>Hiển thị <strong>{sortedGroupedDomains.length}</strong> root domains ({domains.length} vhosts)</span>
          <span>Nhấn vào tên cột để sắp xếp</span>
        </div>
      </div>
    {/if}
  {/if}

  <!-- Create Website Modal -->
  {#if showCreateModal}
    <div class="fixed inset-0 z-50 flex items-center justify-center bg-black/60 p-4 backdrop-blur-xs">
      <div class="w-full max-w-lg rounded-2xl border border-border bg-card shadow-2xl overflow-hidden transform transition-all">
        <!-- Modal Header -->
        <div class="flex items-center justify-between border-b border-border px-6 py-4">
          <div>
            <h3 class="text-base font-medium text-foreground">Thêm Website mới</h3>
            <p class="text-xs text-muted-foreground">Tạo cấu hình Nginx, cấp phát root folder & DB</p>
          </div>
          <button
            type="button"
            on:click={() => !createLoading && (showCreateModal = false)}
            class="rounded-lg p-1.5 text-muted-foreground transition-colors hover:bg-secondary hover:text-foreground"
          >
            <X size={16} />
          </button>
        </div>

        <!-- Modal Form -->
        <form on:submit={handleCreateWebsite}>
          <div class="space-y-4 p-6">
            <!-- Domain Name Input -->
            <div class="space-y-2">
              <label for="domainName" class="text-xs font-light text-muted-foreground">Tên Domain</label>
              <input
                id="domainName"
                type="text"
                bind:value={domainName}
                class="w-full rounded-lg border border-border bg-secondary/30 px-4 py-2 text-sm focus:outline-none focus:ring-1 focus:ring-blue-500"
                placeholder="example.com hoặc shop.thuc.me"
                required
                disabled={createLoading}
              />
            </div>

            <!-- Website Type Select -->
            <div class="space-y-2">
              <!-- svelte-ignore a11y-label-has-associated-control -->
              <label class="text-xs font-light text-muted-foreground">Loại Website</label>
              <div class="grid grid-cols-3 gap-2">
                <button
                  type="button"
                  on:click={() => { websiteType = "static"; createDb = false; }}
                  class="flex flex-col items-center gap-1 rounded-xl border p-3 text-center transition-all {websiteType === 'static' ? 'border-blue-500 bg-blue-500/10 text-blue-400' : 'border-border bg-secondary/10 hover:bg-secondary/20 text-muted-foreground'}"
                  disabled={createLoading}
                >
                  <Globe size={18} />
                  <span class="text-[10px] font-medium">Static (HTML)</span>
                </button>

                <button
                  type="button"
                  on:click={() => websiteType = "php"}
                  class="flex flex-col items-center gap-1 rounded-xl border p-3 text-center transition-all {websiteType === 'php' ? 'border-indigo-500 bg-indigo-500/10 text-indigo-400' : 'border-border bg-secondary/10 hover:bg-secondary/20 text-muted-foreground'}"
                  disabled={createLoading}
                >
                  <Database size={18} />
                  <span class="text-[10px] font-medium">PHP Application</span>
                </button>

                <button
                  type="button"
                  on:click={() => { websiteType = "proxy"; createDb = false; }}
                  class="flex flex-col items-center gap-1 rounded-xl border p-3 text-center transition-all {websiteType === 'proxy' ? 'border-orange-500 bg-orange-500/10 text-orange-400' : 'border-border bg-secondary/10 hover:bg-secondary/20 text-muted-foreground'}"
                  disabled={createLoading}
                >
                  <ArrowRight size={18} />
                  <span class="text-[10px] font-medium">Reverse Proxy</span>
                </button>
              </div>
            </div>

            <!-- PHP Version Select -->
            {#if websiteType === "php"}
              <div class="space-y-2">
                <!-- svelte-ignore a11y-label-has-associated-control -->
                <label class="text-xs font-light text-muted-foreground">Phiên bản PHP</label>
                <div class="grid grid-cols-2 gap-2">
                  <button
                    type="button"
                    on:click={() => phpVersion = "8.3"}
                    class="rounded-lg border py-2 text-center text-xs transition-all {phpVersion === '8.3' ? 'border-blue-500 bg-blue-500/10 text-blue-400' : 'border-border bg-secondary/10 text-muted-foreground'}"
                    disabled={createLoading}
                  >
                    PHP 8.3 (Mặc định)
                  </button>
                  <button
                    type="button"
                    on:click={() => phpVersion = "7.4"}
                    class="rounded-lg border py-2 text-center text-xs transition-all {phpVersion === '7.4' ? 'border-blue-500 bg-blue-500/10 text-blue-400' : 'border-border bg-secondary/10 text-muted-foreground'}"
                    disabled={createLoading}
                  >
                    PHP 7.4
                  </button>
                </div>
              </div>
            {/if}

            <!-- Proxy Pass Target -->
            {#if websiteType === "proxy"}
              <div class="space-y-2">
                <label for="proxyPass" class="text-xs font-light text-muted-foreground">Proxy Destination (Nơi chuyển tiếp)</label>
                <input
                  id="proxyPass"
                  type="text"
                  bind:value={proxyPass}
                  class="w-full rounded-lg border border-border bg-secondary/30 px-4 py-2 text-sm focus:outline-none focus:ring-1 focus:ring-blue-500"
                  placeholder="http://127.0.0.1:3000"
                  required
                  disabled={createLoading}
                />
              </div>
            {/if}

            <!-- Checkboxes -->
            <div class="grid grid-cols-1 sm:grid-cols-2 gap-3 pt-2">
              {#if websiteType === "php"}
                <!-- svelte-ignore a11y-label-has-associated-control -->
                <label class="flex items-center gap-3 rounded-xl border border-border bg-secondary/10 px-4 py-3 cursor-pointer select-none">
                  <input
                    type="checkbox"
                    bind:checked={createDb}
                    class="h-4 w-4 rounded border-zinc-700 bg-zinc-800 focus:ring-1 focus:ring-blue-500"
                    disabled={createLoading}
                  />
                  <div class="flex flex-col">
                    <span class="text-xs font-medium text-foreground">Tạo Database</span>
                    <span class="text-[9px] text-muted-foreground">Sinh DB & User tự động</span>
                  </div>
                </label>
              {/if}

              <!-- svelte-ignore a11y-label-has-associated-control -->
              <label class="flex items-center gap-3 rounded-xl border border-border bg-secondary/10 px-4 py-3 cursor-pointer select-none">
                <input
                  type="checkbox"
                  bind:checked={enableSSL}
                  class="h-4 w-4 rounded border-zinc-700 bg-zinc-800 focus:ring-1 focus:ring-blue-500"
                  disabled={createLoading}
                />
                <div class="flex flex-col">
                  <span class="text-xs font-medium text-foreground flex items-center gap-1">
                    SSL Let's Encrypt <ShieldCheck size={11} class="text-emerald-400" />
                  </span>
                  <span class="text-[9px] text-muted-foreground">Tự động cấu hình HTTPS</span>
                </div>
              </label>
            </div>

            <!-- Messages -->
            {#if createError}
              <p class="text-xs text-rose-400 text-center bg-rose-500/10 border border-rose-500/20 py-2 rounded-lg">{createError}</p>
            {/if}
            {#if createSuccess}
              <p class="text-xs text-emerald-400 text-center bg-emerald-500/10 border border-emerald-500/20 py-2 rounded-lg">{createSuccess}</p>
            {/if}
          </div>

          <!-- Modal Footer -->
          <div class="flex items-center justify-end gap-3 border-t border-border px-6 py-4">
            <button
              type="button"
              on:click={() => showCreateModal = false}
              disabled={createLoading}
              class="rounded-lg border border-border px-4 py-2 text-xs font-medium text-muted-foreground transition-colors hover:bg-secondary hover:text-foreground disabled:opacity-50"
            >
              Hủy bỏ
            </button>
            <button
              type="submit"
              disabled={createLoading || !!createSuccess}
              class="inline-flex h-9 items-center justify-center gap-2 rounded-lg bg-blue-600 px-5 text-xs font-medium text-white transition-colors hover:bg-blue-700 disabled:opacity-50"
            >
              {#if createLoading}
                <Loader2 size={13} class="animate-spin" />
                <span>Đang xử lý...</span>
              {:else}
                <span>Tạo Website</span>
              {/if}
            </button>
          </div>
        </form>
      </div>
    </div>
  {/if}

  <!-- SSL Detail Modal -->
  {#if showSSLModal && selectedSSLDomain}
    <div class="fixed inset-0 z-[9900] flex items-center justify-center bg-black/60 p-4 backdrop-blur-xs">
      <div class="w-full max-w-md rounded-2xl border border-border bg-card shadow-2xl overflow-hidden transform transition-all">
        <!-- Modal Header -->
        <div class="flex items-center justify-between border-b border-border px-6 py-4">
          <div class="flex items-center gap-2">
            <Shield class="text-emerald-500" size={18} />
            <h3 class="text-base font-semibold text-foreground">Chi tiết SSL Certificate</h3>
          </div>
          <button
            type="button"
            on:click={() => showSSLModal = false}
            class="rounded-lg p-1.5 text-muted-foreground transition-colors hover:bg-secondary hover:text-foreground"
          >
            <X size={16} />
          </button>
        </div>

        <!-- Modal Body -->
        <div class="p-6 space-y-4">
          <div class="grid grid-cols-3 gap-2 py-1.5 border-b border-border/50 text-xs">
            <span class="text-muted-foreground font-light">Tên miền</span>
            <span class="col-span-2 font-semibold text-foreground">{selectedSSLDomain.domain}</span>
          </div>
          <div class="grid grid-cols-3 gap-2 py-1.5 border-b border-border/50 text-xs">
            <span class="text-muted-foreground font-light">Nhà phát hành</span>
            <span class="col-span-2 text-foreground font-mono">{selectedSSLDomain.ssl_issuer || "Let's Encrypt"}</span>
          </div>
          <div class="grid grid-cols-3 gap-2 py-1.5 border-b border-border/50 text-xs">
            <span class="text-muted-foreground font-light">Ngày hết hạn</span>
            <span class="col-span-2 text-foreground font-mono">{formatDate(selectedSSLDomain.ssl_expiry)}</span>
          </div>
          <div class="grid grid-cols-3 gap-2 py-1.5 text-xs">
            <span class="text-muted-foreground font-light">Thời hạn còn lại</span>
            <span class="col-span-2 font-semibold font-mono">
              <span class={selectedSSLDomain.ssl_days && selectedSSLDomain.ssl_days <= 15 ? "text-rose-500 font-bold" : selectedSSLDomain.ssl_days && selectedSSLDomain.ssl_days <= 30 ? "text-amber-500" : "text-emerald-500"}>
                {selectedSSLDomain.ssl_days} ngày
              </span>
            </span>
          </div>
        </div>

        <!-- Modal Footer -->
        <div class="flex items-center justify-end gap-3 border-t border-border px-6 py-4 bg-secondary/10">
          <button
            type="button"
            on:click={() => showSSLModal = false}
            class="rounded-lg border border-border px-4 py-2 text-xs font-semibold text-muted-foreground transition-colors hover:bg-secondary hover:text-foreground"
          >
            Đóng
          </button>
          <button
            type="button"
            on:click={() => handleRenewSSL(selectedSSLDomain?.domain || "")}
            disabled={sslActionLoading}
            class="inline-flex h-9 items-center justify-center gap-2 rounded-lg bg-blue-600 px-5 text-xs font-semibold text-white transition-colors hover:bg-blue-700 disabled:opacity-50"
          >
            {#if sslActionLoading}
              <Loader2 size={13} class="animate-spin" />
              <span>Đang gia hạn...</span>
            {:else}
              <RefreshCw size={13} />
              <span>Gia hạn SSL (Renew)</span>
            {/if}
          </button>
        </div>
      </div>
    </div>
  {/if}

  <!-- Confirm Issue SSL Modal -->
  <ConfirmModal
    bind:isOpen={showIssueConfirm}
    title="Kích hoạt Let's Encrypt SSL"
    message="Bạn có muốn kích hoạt và cấp chứng chỉ Let's Encrypt SSL miễn phí cho tên miền '{domainToIssueSSL?.domain}' không? Tên miền cần phải được cấu hình DNS trỏ đúng về địa chỉ IP của máy chủ này để quá trình cấp chứng chỉ thành công."
    confirmLabel="Kích hoạt (Issue)"
    cancelLabel="Hủy"
    variant="info"
    onConfirm={() => handleIssueSSL(domainToIssueSSL?.domain || "")}
  />

</div>
