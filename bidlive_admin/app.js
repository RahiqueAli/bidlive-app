// bidlive_admin/app.js

import { initializeApp } from "https://www.gstatic.com/firebasejs/10.8.0/firebase-app.js";
import { 
  getAuth, 
  signInWithEmailAndPassword, 
  signInWithPopup,
  GoogleAuthProvider,
  onAuthStateChanged, 
  signOut 
} from "https://www.gstatic.com/firebasejs/10.8.0/firebase-auth.js";
import { 
  getFirestore, 
  doc, 
  getDoc, 
  updateDoc, 
  deleteDoc, 
  collection, 
  query, 
  where, 
  orderBy, 
  onSnapshot, 
  runTransaction, 
  writeBatch, 
  getDocs 
} from "https://www.gstatic.com/firebasejs/10.8.0/firebase-firestore.js";

// Firebase Configuration (from firebase_options.dart)
const firebaseConfig = {
  apiKey: "AIzaSyAiWK_cZnE4V7reBc-5rlq41Qnaozn67yY",
  authDomain: "bidlive-b3e11.firebaseapp.com",
  projectId: "bidlive-b3e11",
  storageBucket: "bidlive-b3e11.firebasestorage.app",
  messagingSenderId: "658694783987",
  appId: "1:658694783987:web:30a776453dc3a4d90b8886",
  measurementId: "G-NFBW9E7GGT"
};

// Initialize Firebase
const app = initializeApp(firebaseConfig);
const auth = getAuth(app);
const db = getFirestore(app);
const googleProvider = new GoogleAuthProvider();

// Application State
let currentUserDoc = null;
let rawAuctions = [];
let rawUsers = [];
let unsubscribeAuctions = null;
let unsubscribeUsers = null;

// UI Elements Cache
const elLoader = document.getElementById("global-loader");
const elAuthScreen = document.getElementById("auth-screen");
const elLoginForm = document.getElementById("login-form");
const elLoginEmail = document.getElementById("login-email");
const elLoginPassword = document.getElementById("login-password");
const elLoginError = document.getElementById("login-error");
const elLoginErrorText = document.getElementById("login-error-text");
const elGoogleLoginBtn = document.getElementById("google-login-btn");

const elDashboardScreen = document.getElementById("dashboard-screen");
const elCurrentTabTitle = document.getElementById("current-tab-title");
const elAdminName = document.getElementById("admin-name");
const elAdminEmail = document.getElementById("admin-email");
const elAdminAvatar = document.getElementById("admin-avatar");
const elLogoutBtn = document.getElementById("logout-btn");

// Modals Cache
const elModalRestart = document.getElementById("modal-restart");
const elModalBalance = document.getElementById("modal-balance");
const elModalRole = document.getElementById("modal-role");
const elModalConfirm = document.getElementById("modal-confirm");

// Modal Buttons and Inputs
const btnConfirmRestart = document.getElementById("confirm-restart-btn");
const btnConfirmBalance = document.getElementById("confirm-balance-btn");
const btnConfirmRole = document.getElementById("confirm-role-btn");
const btnConfirmAction = document.getElementById("confirm-action-btn");
const inputBalanceAmount = document.getElementById("balance-amount");

// State for active items inside modals
let activeAuctionId = null;
let activeUserId = null;
let activeConfirmAction = null; // 'cancel' | 'delete'

// ─── AUTHENTICATION FLOW ────────────────────────────────────────────────────

// Shared: Verify user is admin after Firebase Auth sign-in
async function verifyAdminAccess(uid) {
  const userDocRef = doc(db, "users", uid);
  const userDocSnap = await getDoc(userDocRef);
  
  if (userDocSnap.exists()) {
    const userData = userDocSnap.data();
    if (userData.role === "admin") {
      currentUserDoc = userData;
      showToast("Authenticated successfully!", "check_circle");
      return true;
    } else {
      await signOut(auth);
      showLoginError("Access Denied: You do not have administrator privileges.");
      return false;
    }
  } else {
    await signOut(auth);
    showLoginError("User record not found in database. Please use the Setup Admin page first.");
    return false;
  }
}

// Handle Login Form Submission (Email/Password)
elLoginForm.addEventListener("submit", async (e) => {
  e.preventDefault();
  showLoader(true);
  hideLoginError();

  const email = elLoginEmail.value.trim();
  const password = elLoginPassword.value;

  try {
    const userCredential = await signInWithEmailAndPassword(auth, email, password);
    await verifyAdminAccess(userCredential.user.uid);
  } catch (error) {
    console.error("Login failed:", error);
    let errorMsg = "Incorrect email or password. Please try again.";
    if (error.code === "auth/invalid-credential") {
      errorMsg = "Invalid credentials. Please verify your email and password.";
    } else if (error.code === "auth/too-many-requests") {
      errorMsg = "Access temporarily blocked due to too many failed attempts. Try again later.";
    }
    showLoginError(errorMsg);
  } finally {
    showLoader(false);
  }
});

// Handle Google Sign-In Button
elGoogleLoginBtn.addEventListener("click", async () => {
  showLoader(true);
  hideLoginError();

  try {
    const result = await signInWithPopup(auth, googleProvider);
    await verifyAdminAccess(result.user.uid);
  } catch (error) {
    console.error("Google sign-in failed:", error);
    if (error.code === "auth/popup-closed-by-user") {
      showLoginError("Google sign-in was cancelled. Please try again.");
    } else {
      showLoginError("Google sign-in failed: " + error.message);
    }
  } finally {
    showLoader(false);
  }
});

// Logout Button Click
elLogoutBtn.addEventListener("click", async () => {
  showLoader(true);
  try {
    await signOut(auth);
    showToast("Signed out successfully", "logout");
  } catch (error) {
    console.error("Sign out error:", error);
    showToast("Failed to sign out", "error");
  } finally {
    showLoader(false);
  }
});

// Monitor Auth State Changes
onAuthStateChanged(auth, async (user) => {
  if (user) {
    try {
      showLoader(true);
      const userDocRef = doc(db, "users", user.uid);
      const userDocSnap = await getDoc(userDocRef);
      
      if (userDocSnap.exists() && userDocSnap.data().role === "admin") {
        currentUserDoc = userDocSnap.data();
        setupAdminDashboard(user);
      } else {
        await signOut(auth);
        showAuthScreen();
      }
    } catch (err) {
      console.error("Auth state check failed:", err);
      await signOut(auth);
      showAuthScreen();
    } finally {
      showLoader(false);
    }
  } else {
    showAuthScreen();
  }
});

function showAuthScreen() {
  cleanupRealtimeListeners();
  elAuthScreen.classList.remove("hidden");
  elDashboardScreen.classList.add("hidden");
  // Clean inputs
  elLoginEmail.value = "";
  elLoginPassword.value = "";
}

function setupAdminDashboard(user) {
  elAuthScreen.classList.add("hidden");
  elDashboardScreen.classList.remove("hidden");

  // Populate Admin info
  const name = currentUserDoc.name || "Administrator";
  elAdminName.innerText = name;
  elAdminEmail.innerText = user.email;
  elAdminAvatar.innerText = name.charAt(0).toUpperCase();

  // Reset navigation tabs
  switchTab("overview");

  // Start real-time snapshot listeners
  initRealtimeListeners();
}

function showLoginError(msg) {
  elLoginErrorText.innerText = msg;
  elLoginError.classList.remove("hidden");
}

function hideLoginError() {
  elLoginError.classList.add("hidden");
}

// ─── NAVIGATION TABS ─────────────────────────────────────────────────────────

document.querySelectorAll(".nav-item").forEach((btn) => {
  btn.addEventListener("click", () => {
    const tabName = btn.getAttribute("data-tab");
    switchTab(tabName);
  });
});

function switchTab(tabName) {
  // Update sidebar active states
  document.querySelectorAll(".nav-item").forEach((nav) => {
    if (nav.getAttribute("data-tab") === tabName) {
      nav.classList.add("active");
    } else {
      nav.classList.remove("active");
    }
  });

  // Show corresponding tab pane
  document.querySelectorAll(".tab-pane").forEach((pane) => {
    if (pane.id === `tab-${tabName}`) {
      pane.classList.add("active");
    } else {
      pane.classList.remove("active");
    }
  });

  // Update Page Title
  elCurrentTabTitle.innerText = tabName.charAt(0).toUpperCase() + tabName.slice(1);
}

// ─── REALTIME FIRESTORE SUBSCRIPTIONS ────────────────────────────────────────

function initRealtimeListeners() {
  showLoader(true);
  
  // Safe helper to parse Firestore Timestamp / Date / milliseconds
  const getMillis = (val) => {
    if (!val) return 0;
    if (typeof val.toDate === "function") return val.toDate().getTime();
    if (val instanceof Date) return val.getTime();
    if (typeof val === "string") return new Date(val).getTime();
    if (typeof val === "number") return val;
    if (val.seconds !== undefined) return val.seconds * 1000 + (val.nanoseconds || 0) / 1000000;
    return 0;
  };

  // 1. Auctions subscription (in-memory sort by createdAt desc)
  const auctionsQuery = query(collection(db, "auctions"));
  unsubscribeAuctions = onSnapshot(auctionsQuery, (snapshot) => {
    rawAuctions = snapshot.docs.map(doc => ({ auctionId: doc.id, ...doc.data() }));
    rawAuctions.sort((a, b) => getMillis(b.createdAt) - getMillis(a.createdAt));
    updateOverviewStats();
    renderAuctionsTable();
    showLoader(false);
  }, (error) => {
    console.error("Auctions subscription error:", error);
    showToast("Error syncing auctions database", "error");
    showLoader(false);
  });

  // 2. Users subscription (in-memory sort by createdAt desc)
  const usersQuery = query(collection(db, "users"));
  unsubscribeUsers = onSnapshot(usersQuery, (snapshot) => {
    rawUsers = snapshot.docs.map(doc => ({ uid: doc.id, ...doc.data() }));
    rawUsers.sort((a, b) => getMillis(b.createdAt) - getMillis(a.createdAt));
    updateOverviewStats();
    renderUsersTable();
  }, (error) => {
    console.error("Users subscription error:", error);
    showToast("Error syncing users database", "error");
  });
}

function cleanupRealtimeListeners() {
  if (unsubscribeAuctions) {
    unsubscribeAuctions();
    unsubscribeAuctions = null;
  }
  if (unsubscribeUsers) {
    unsubscribeUsers();
    unsubscribeUsers = null;
  }
  rawAuctions = [];
  rawUsers = [];
}

// ─── STATISTICS COMPUTATIONS ─────────────────────────────────────────────────

function updateOverviewStats() {
  // Metric counts
  const totalUsers = rawUsers.length;
  const liveCount = rawAuctions.filter(a => a.status === "live").length;
  const endedCount = rawAuctions.filter(a => a.status === "ended").length;
  const scheduledCount = rawAuctions.filter(a => a.status === "scheduled").length;
  const cancelledCount = rawAuctions.filter(a => a.status === "cancelled").length;

  // Circulating cash balance
  const circulatingVal = rawUsers.reduce((sum, u) => sum + (Number(u.walletBalance) || 0), 0);

  // Averages
  const avgWallet = totalUsers > 0 ? circulatingVal / totalUsers : 0;
  const totalBids = rawAuctions.reduce((sum, a) => sum + (Number(a.bidCount) || 0), 0);
  const avgBids = rawAuctions.length > 0 ? totalBids / rawAuctions.length : 0;

  // Update Overview DOM
  document.getElementById("stat-total-users").innerText = totalUsers.toLocaleString();
  document.getElementById("stat-live-auctions").innerText = liveCount.toLocaleString();
  document.getElementById("stat-ended-auctions").innerText = endedCount.toLocaleString();
  document.getElementById("stat-scheduled-auctions").innerText = scheduledCount.toLocaleString();
  document.getElementById("stat-circulating-value").innerText = formatCurrency(circulatingVal);

  // Update Quick metrics
  document.getElementById("metric-cancelled-auctions").innerText = cancelledCount.toLocaleString();
  document.getElementById("metric-avg-wallet").innerText = formatCurrency(avgWallet);
  document.getElementById("metric-avg-bids").innerText = avgBids.toFixed(1);
}

// ─── AUCTIONS MANAGEMENT PANEL ───────────────────────────────────────────────

const elAuctionSearchInput = document.getElementById("auction-search-input");
elAuctionSearchInput.addEventListener("input", renderAuctionsTable);

// Filter chip selection logic
document.querySelectorAll("#auction-filter-chips .chip").forEach((chip) => {
  chip.addEventListener("click", () => {
    document.querySelectorAll("#auction-filter-chips .chip").forEach(c => c.classList.remove("active"));
    chip.classList.add("active");
    renderAuctionsTable();
  });
});

function getActiveAuctionStatusFilter() {
  const activeChip = document.querySelector("#auction-filter-chips .chip.active");
  return activeChip ? activeChip.getAttribute("data-status") : "All";
}

function renderAuctionsTable() {
  const tbody = document.getElementById("auctions-tbody");
  tbody.innerHTML = "";

  const searchQuery = elAuctionSearchInput.value.trim().toLowerCase();
  const statusFilter = getActiveAuctionStatusFilter();

  const filtered = rawAuctions.filter((a) => {
    // 1. Search Query Match
    const matchesSearch = 
      (a.title || "").toLowerCase().includes(searchQuery) ||
      (a.category || "").toLowerCase().includes(searchQuery) ||
      (a.sellerName || "").toLowerCase().includes(searchQuery);

    if (!matchesSearch) return false;

    // 2. Status Match
    if (statusFilter === "All") return true;
    if (statusFilter === "Live") return a.status === "live";
    if (statusFilter === "Scheduled") return a.status === "scheduled";
    if (statusFilter === "Ended") return a.status === "ended";
    if (statusFilter === "Cancelled") return a.status === "cancelled";

    return true;
  });

  if (filtered.length === 0) {
    tbody.innerHTML = `<tr><td colspan="5" class="text-center" style="color: var(--text-muted); padding: 40px 0;">No auctions match search filters.</td></tr>`;
    return;
  }

  filtered.forEach((a) => {
    const tr = document.createElement("tr");

    // Status Badge
    let statusClass = "badge-scheduled";
    let statusText = "Scheduled";
    if (a.status === "live") {
      statusClass = "badge-live";
      statusText = "Live";
    } else if (a.status === "ended") {
      statusClass = "badge-ended";
      statusText = "Ended";
    } else if (a.status === "cancelled") {
      statusClass = "badge-cancelled";
      statusText = "Cancelled";
    }

    const currentBidVal = formatCurrency(Number(a.currentBid) || Number(a.startingBid) || 0);
    const seller = a.sellerName || "Unknown Seller";

    // Item Profile Column
    const thumbUrl = a.thumbnailUrl ? a.thumbnailUrl : "";
    const hasThumb = thumbUrl.length > 0;
    const imgHtml = hasThumb 
      ? `<img class="table-item-thumb" src="${thumbUrl}" alt="">` 
      : `<div class="table-item-thumb" style="display: flex; align-items: center; justify-content: center; background: var(--bg-tertiary); color: var(--text-muted);"><span class="material-icons-round">image</span></div>`;

    tr.innerHTML = `
      <td>
        <div class="table-item-profile">
          ${imgHtml}
          <div class="table-item-info">
            <h4>${escapeHTML(a.title)}</h4>
            <p>${escapeHTML(a.category || "Uncategorized")} • <span class="badge ${statusClass}">${statusText}</span></p>
          </div>
        </div>
      </td>
      <td><strong>${currentBidVal}</strong></td>
      <td>${a.bidCount || 0} bids</td>
      <td>${escapeHTML(seller)}</td>
      <td class="text-right">
        <div class="action-buttons-cell">
          <button class="btn-icon btn-icon-success action-restart-btn" data-id="${a.auctionId}" data-title="${escapeHTML(a.title)}" title="Restart Auction">
            <span class="material-icons-round">refresh</span>
          </button>
          <button class="btn-icon btn-icon-danger action-cancel-btn" data-id="${a.auctionId}" data-title="${escapeHTML(a.title)}" title="Cancel Auction">
            <span class="material-icons-round">cancel</span>
          </button>
          <button class="btn-icon btn-icon-danger action-delete-btn" data-id="${a.auctionId}" data-title="${escapeHTML(a.title)}" title="Delete Permanently">
            <span class="material-icons-round">delete_outline</span>
          </button>
        </div>
      </td>
    `;

    // Hook listeners
    tr.querySelector(".action-restart-btn").addEventListener("click", () => {
      openRestartModal(a.auctionId, a.title);
    });

    tr.querySelector(".action-cancel-btn").addEventListener("click", () => {
      openConfirmModal("cancel", a.auctionId, `Are you sure you want to cancel the auction "${a.title}"? Bidding will be closed instantly.`);
    });

    tr.querySelector(".action-delete-btn").addEventListener("click", () => {
      openConfirmModal("delete", a.auctionId, `Warning: This will delete "${a.title}" permanently from Firestore. This action cannot be undone.`, true);
    });

    tbody.appendChild(tr);
  });
}

// ─── USERS MANAGEMENT PANEL ──────────────────────────────────────────────────

const elUserSearchInput = document.getElementById("user-search-input");
elUserSearchInput.addEventListener("input", renderUsersTable);

function renderUsersTable() {
  const tbody = document.getElementById("users-tbody");
  tbody.innerHTML = "";

  const searchQuery = elUserSearchInput.value.trim().toLowerCase();

  const filtered = rawUsers.filter((u) => {
    const matchesSearch = 
      (u.name || "").toLowerCase().includes(searchQuery) ||
      (u.email || "").toLowerCase().includes(searchQuery) ||
      (u.role || "").toLowerCase().includes(searchQuery);

    return matchesSearch;
  });

  if (filtered.length === 0) {
    tbody.innerHTML = `<tr><td colspan="4" class="text-center" style="color: var(--text-muted); padding: 40px 0;">No users found.</td></tr>`;
    return;
  }

  filtered.forEach((u) => {
    const tr = document.createElement("tr");

    // Role badge
    let roleClass = "badge-bidder";
    if (u.role === "seller") roleClass = "badge-seller";
    if (u.role === "admin") roleClass = "badge-admin";

    // User Avatar column
    const avatarHtml = u.avatarUrl
      ? `<div class="table-user-avatar" style="background-image: url('${u.avatarUrl}')"></div>`
      : `<div class="table-user-avatar">${(u.name || "U").charAt(0).toUpperCase()}</div>`;

    tr.innerHTML = `
      <td>
        <div class="table-item-profile">
          ${avatarHtml}
          <div class="table-item-info">
            <h4>${escapeHTML(u.name)}</h4>
            <p>${escapeHTML(u.email)}</p>
          </div>
        </div>
      </td>
      <td><span class="badge ${roleClass}">${u.role ? u.role.toUpperCase() : "BIDDER"}</span></td>
      <td><strong style="color: var(--success);">${formatCurrency(Number(u.walletBalance) || 0)}</strong></td>
      <td class="text-right">
        <div class="action-buttons-cell">
          <button class="btn-icon action-role-btn" data-id="${u.uid}" data-name="${escapeHTML(u.name)}" title="Change Security Role">
            <span class="material-icons-round">badge</span>
          </button>
          <button class="btn-icon btn-icon-success action-balance-btn" data-id="${u.uid}" data-name="${escapeHTML(u.name)}" title="Adjust Wallet Balance">
            <span class="material-icons-round">account_balance_wallet</span>
          </button>
        </div>
      </td>
    `;

    // Hook listeners
    tr.querySelector(".action-role-btn").addEventListener("click", () => {
      openRoleModal(u.uid, u.name, u.role);
    });

    tr.querySelector(".action-balance-btn").addEventListener("click", () => {
      openBalanceModal(u.uid, u.name, Number(u.walletBalance) || 0);
    });

    tbody.appendChild(tr);
  });
}

// ─── MODAL CONTROLS & EVENT HANDLERS ─────────────────────────────────────────

// Hook closing buttons on all modals
document.querySelectorAll("[data-close]").forEach((btn) => {
  btn.addEventListener("click", () => {
    const modalId = btn.getAttribute("data-close");
    closeModal(modalId);
  });
});

function openModal(modalEl) {
  modalEl.classList.remove("hidden");
}

function closeModal(modalId) {
  document.getElementById(modalId).classList.add("hidden");
}

// 1. Restart Modal Logic
function openRestartModal(auctionId, title) {
  activeAuctionId = auctionId;
  document.getElementById("restart-auction-title").innerText = title;
  
  // Set default selection to 30 Days
  document.querySelectorAll(".duration-chip").forEach(chip => chip.classList.remove("active"));
  document.querySelector(".duration-chip[data-days='30']").classList.add("active");

  openModal(elModalRestart);
}

// Selection handling on duration chips
document.querySelectorAll(".duration-chip").forEach((chip) => {
  chip.addEventListener("click", () => {
    document.querySelectorAll(".duration-chip").forEach(c => c.classList.remove("active"));
    chip.classList.add("active");
  });
});

btnConfirmRestart.addEventListener("click", async () => {
  if (!activeAuctionId) return;
  closeModal("modal-restart");
  showLoader(true);

  const selectedDays = Number(document.querySelector(".duration-chip.active").getAttribute("data-days"));
  
  try {
    const now = new Date();
    const endTime = new Date(now.getTime() + selectedDays * 24 * 60 * 60 * 1000);
    
    // 1. Update main Auction document
    const auctionRef = doc(db, "auctions", activeAuctionId);
    
    // Fetch auction to find startingBid
    const auctionSnap = await getDoc(auctionRef);
    if (!auctionSnap.exists()) throw new Error("Auction not found");
    const startingBid = Number(auctionSnap.data().startingBid) || 0;

    await updateDoc(auctionRef, {
      status: "live",
      startTime: now,
      endTime: endTime,
      currentBid: startingBid,
      currentBidderId: null,
      currentBidderName: null,
      bidCount: 0
    });

    // 2. Fetch and delete previous bids subcollection docs
    const bidsColRef = collection(db, "auctions", activeAuctionId, "bids");
    const bidsSnap = await getDocs(bidsColRef);
    if (bidsSnap.size > 0) {
      const batch = writeBatch(db);
      bidsSnap.forEach((doc) => {
        batch.delete(doc.ref);
      });
      await batch.commit();
    }

    showToast("Auction restarted successfully!", "check_circle");
  } catch (error) {
    console.error("Failed to restart auction:", error);
    showToast("Error: " + error.message, "error");
  } finally {
    showLoader(false);
    activeAuctionId = null;
  }
});

// Bulk Restart All Auctions for 30 Days (1 Month)
const btnRestartAll30d = document.getElementById("restart-all-30d-btn");
if (btnRestartAll30d) {
  btnRestartAll30d.addEventListener("click", async () => {
    if (!rawAuctions.length) {
      showToast("No auctions loaded to restart", "info");
      return;
    }
    showLoader(true);
    try {
      const now = new Date();
      const endTime = new Date(now.getTime() + 30 * 24 * 60 * 60 * 1000);
      const batch = writeBatch(db);

      for (const auction of rawAuctions) {
        const id = auction.auctionId || auction.id;
        if (!id) continue;
        const auctionRef = doc(db, "auctions", id);
        const startingBid = Number(auction.startingBid) || 0;
        batch.update(auctionRef, {
          status: "live",
          startTime: now,
          endTime: endTime,
          currentBid: startingBid,
          currentBidderId: null,
          currentBidderName: null,
          bidCount: 0
        });

        const bidsColRef = collection(db, "auctions", id, "bids");
        const bidsSnap = await getDocs(bidsColRef);
        bidsSnap.forEach((b) => batch.delete(b.ref));
      }

      await batch.commit();
      showToast(`Restarted ${rawAuctions.length} auctions for 30 days!`, "check_circle");
    } catch (error) {
      console.error("Failed to restart all auctions:", error);
      showToast("Error: " + error.message, "error");
    } finally {
      showLoader(false);
    }
  });
}

// Add 10 Diverse Sample Auction Lots with Detailed Specifications
const btnSeedLots = document.getElementById("seed-lots-btn");
if (btnSeedLots) {
  btnSeedLots.addEventListener("click", async () => {
    showLoader(true);
    try {
      const now = new Date();
      const end30d = new Date(now.getTime() + 30 * 24 * 60 * 60 * 1000);
      const sellerId = auth.currentUser?.uid || "admin_seed";
      const sellerName = currentUserDoc?.name || "BidLive Curated";

      const sampleLots = [
        {
          id: "seed_macbook_m3_max",
          title: "Apple MacBook Pro 16\" M3 Max (64GB / 2TB)",
          description: "Space Black flagship workstation with AppleCare+ coverage, original box, and MagSafe 3 charger.",
          category: "Electronics",
          condition: "like_new",
          images: ["https://images.unsplash.com/photo-1517336714731-489689fd1ca8?w=900"],
          startingBid: 2200,
          reservePrice: 2500,
          buyItNowPrice: 3400,
          location: "San Francisco, CA",
          specifications: { Chip: "Apple M3 Max 16-Core", RAM: "64GB Unified", Storage: "2TB NVMe SSD", Warranty: "AppleCare+ 2027" }
        },
        {
          id: "seed_kohli_match_bat",
          title: "Signed Virat Kohli Match-Grade English Willow Bat",
          description: "Authenticated match-spec Grade-A English willow bat with tamper-proof hologram COA.",
          category: "Sports",
          condition: "new",
          images: ["https://images.unsplash.com/photo-1531415074968-036ba1b575da?w=900"],
          startingBid: 850,
          reservePrice: 1200,
          buyItNowPrice: 2200,
          location: "Bengaluru, IN",
          specifications: { Willow: "Grade 1A English", Auth: "Hologram COA", Weight: "1180g", Edition: "Limited" }
        },
        {
          id: "seed_charizard_psa9",
          title: "1999 Pokemon Base Set Charizard Holo #4 (PSA 9)",
          description: "Iconic 1999 Wizards of the Coast Base Set Charizard Holo graded Mint 9 by PSA.",
          category: "Collectibles",
          condition: "like_new",
          images: ["https://images.unsplash.com/photo-1613771404784-3a5686aa2be3?w=900"],
          startingBid: 1200,
          reservePrice: 1500,
          buyItNowPrice: 2600,
          location: "Tokyo, JP",
          specifications: { Grade: "PSA 9 Mint", Year: "1999", Set: "WOTC Base", CardNo: "#4/102" }
        },
        {
          id: "seed_porsche_gt3_model",
          title: "Porsche 911 GT3 RS 1:8 Amalgam Collector Model",
          description: "Hand-built museum-grade 1:8 scale model with opening doors, carbon wing, and acrylic display case.",
          category: "Vehicles",
          condition: "new",
          images: ["https://images.unsplash.com/photo-1503376780353-7e6692767b70?w=900"],
          startingBid: 1500,
          reservePrice: 1800,
          buyItNowPrice: 2900,
          location: "Stuttgart, DE",
          specifications: { Scale: "1:8", Material: "Resin & Carbon", Edition: "199 Units", Display: "Acrylic Case" }
        },
        {
          id: "seed_omega_moonwatch",
          title: "Omega Speedmaster Professional Moonwatch 3861",
          description: "Sapphire sandwich chronograph with Co-Axial Master Chronometer Caliber 3861, full box & papers.",
          category: "Jewellery",
          condition: "like_new",
          images: ["https://images.unsplash.com/photo-1523170335258-f5ed11844a49?w=900"],
          startingBid: 4800,
          reservePrice: 5400,
          buyItNowPrice: 6900,
          location: "Zurich, CH",
          specifications: { Caliber: "Omega 3861", Case: "42mm Steel", Crystal: "Sapphire", Papers: "Full Set" }
        },
        {
          id: "seed_jordan1_chicago",
          title: "Air Jordan 1 Retro High OG Chicago (Deadstock US 10)",
          description: "Deadstock pair verified for authenticity, original box, and extra laces included.",
          category: "Fashion",
          condition: "new",
          images: ["https://images.unsplash.com/photo-1552346154-21d32810aba3?w=900"],
          startingBid: 420,
          reservePrice: 500,
          buyItNowPrice: 850,
          location: "New York, NY",
          specifications: { Size: "US 10 / UK 9", Colorway: "Varsity Red/Black", Status: "Deadstock", Box: "OG Included" }
        },
        {
          id: "seed_eames_lounge",
          title: "Herman Miller Eames Lounge Chair & Ottoman",
          description: "Molded walnut veneer shell with supple black aniline leather cushions. Authentic Herman Miller badge.",
          category: "Furniture",
          condition: "like_new",
          images: ["https://images.unsplash.com/photo-1567538096630-e0c55bd6374c?w=900"],
          startingBid: 3200,
          reservePrice: 3800,
          buyItNowPrice: 5200,
          location: "Chicago, IL",
          specifications: { Shell: "7-Ply Walnut", Leather: "Full-Grain Black", Maker: "Herman Miller", Set: "Chair + Ottoman" }
        },
        {
          id: "seed_banksy_print",
          title: "Banksy 'Girl with Balloon' Framed Museum Print",
          description: "Archival giclee print on 310gsm Hahnemuhle cotton rag paper in gallery oak frame.",
          category: "Art",
          condition: "new",
          images: ["https://images.unsplash.com/photo-1579783902614-a3fb3927b6a5?w=900"],
          startingBid: 320,
          reservePrice: 400,
          buyItNowPrice: 750,
          location: "London, UK",
          specifications: { Medium: "Archival Giclee", Paper: "310gsm Cotton", Size: "24 x 36 in", Frame: "Gallery Oak" }
        },
        {
          id: "seed_sony_a7rv",
          title: "Sony Alpha A7R V 61MP Mirrorless Body + 24-70 GM II",
          description: "Low shutter count (<2,500) professional kit with AI autofocus and flagship G Master zoom lens.",
          category: "Electronics",
          condition: "like_new",
          images: ["https://images.unsplash.com/photo-1516035069371-29a1b244cc32?w=900"],
          startingBid: 3400,
          reservePrice: 3900,
          buyItNowPrice: 5100,
          location: "Austin, TX",
          specifications: { Sensor: "61MP Full-Frame", Lens: "24-70mm f/2.8 GM II", Shutter: "2,410 actuations", Video: "8K 24p" }
        },
        {
          id: "seed_first_edition_lotr",
          title: "The Lord of the Rings Collectors Hardcover Boxed Set",
          description: "Deluxe cloth-bound illustrated edition with fold-out Middle-earth maps and slipcase.",
          category: "Books",
          condition: "new",
          images: ["https://images.unsplash.com/photo-1544947950-fa07a98d237f?w=900"],
          startingBid: 85,
          reservePrice: 110,
          buyItNowPrice: 195,
          location: "Oxford, UK",
          specifications: { Binding: "Cloth Hardcover", Maps: "Fold-Out Included", Volumes: "3-Book Slipcase", Print: "Illustrated" }
        }
      ];

      const batch = writeBatch(db);
      for (const lot of sampleLots) {
        const ref = doc(db, "auctions", lot.id);
        batch.set(ref, {
          sellerId,
          sellerName,
          sellerAvatarUrl: null,
          title: lot.title,
          description: lot.description,
          category: lot.category,
          condition: lot.condition,
          images: lot.images,
          startingBid: lot.startingBid,
          reservePrice: lot.reservePrice,
          buyItNowPrice: lot.buyItNowPrice,
          currentBid: lot.startingBid,
          currentBidderId: null,
          currentBidderName: null,
          bidCount: 0,
          bidderIds: [],
          startTime: now,
          endTime: end30d,
          status: "live",
          location: lot.location,
          specifications: lot.specifications,
          createdAt: now
        }, { merge: true });
      }

      await batch.commit();
      showToast("Added 10 new sample lots with specifications!", "check_circle");
    } catch (error) {
      console.error("Failed to seed lots:", error);
      showToast("Error adding sample lots: " + error.message, "error");
    } finally {
      showLoader(false);
    }
  });
}

// 2. Wallet Balance Modal Logic
let userCurrentBalance = 0;
function openBalanceModal(userId, name, currentBalance) {
  activeUserId = userId;
  userCurrentBalance = currentBalance;
  document.getElementById("balance-user-name").innerText = name;
  inputBalanceAmount.value = "";
  
  // Set default type to Add Funds
  document.querySelectorAll(".type-btn").forEach(btn => btn.classList.remove("active"));
  document.querySelector(".type-btn[data-type='add']").classList.add("active");

  openModal(elModalBalance);
}

// Select adjust action type (add or deduct)
document.querySelectorAll(".type-btn").forEach((btn) => {
  btn.addEventListener("click", () => {
    document.querySelectorAll(".type-btn").forEach(b => b.classList.remove("active"));
    btn.classList.add("active");
  });
});

btnConfirmBalance.addEventListener("click", async () => {
  if (!activeUserId) return;
  const amount = parseFloat(inputBalanceAmount.value);

  if (isNaN(amount) || amount <= 0) {
    showToast("Please enter a valid amount", "error");
    return;
  }

  const actionType = document.querySelector(".type-btn.active").getAttribute("data-type");
  const amountChange = actionType === "add" ? amount : -amount;
  const newBalance = userCurrentBalance + amountChange;

  if (newBalance < 0) {
    showToast("Failure: Balance cannot be adjusted below $0.00", "error");
    return;
  }

  closeModal("modal-balance");
  showLoader(true);

  try {
    const userDocRef = doc(db, "users", activeUserId);
    const transId = crypto.randomUUID();
    const transDocRef = doc(db, "transactions", transId);

    // Apply adjustments using Transaction
    await runTransaction(db, async (transaction) => {
      // 1. Update wallet balance
      transaction.update(userDocRef, {
        walletBalance: newBalance
      });

      // 2. Create historical transaction doc
      transaction.set(transDocRef, {
        transactionId: transId,
        userId: activeUserId,
        type: actionType === "add" ? "Admin Deposit" : "Admin Withdrawal",
        amount: amountChange,
        date: new Date(),
        status: "Completed"
      });
    });

    showToast("Balance adjusted successfully!", "check_circle");
  } catch (error) {
    console.error("Balance adjustment failed:", error);
    showToast("Error updating wallet: " + error.message, "error");
  } finally {
    showLoader(false);
    activeUserId = null;
  }
});

// 3. User Role Modal Logic
function openRoleModal(userId, name, currentRole) {
  activeUserId = userId;
  document.getElementById("role-user-name").innerText = name;

  // Set active role button
  document.querySelectorAll(".role-select-btn").forEach(btn => btn.classList.remove("active"));
  const cleanRole = currentRole ? currentRole.toLowerCase() : "bidder";
  const activeBtn = document.querySelector(`.role-select-btn[data-role="${cleanRole}"]`);
  if (activeBtn) activeBtn.classList.add("active");

  openModal(elModalRole);
}

// Select role button selection handler
document.querySelectorAll(".role-select-btn").forEach((btn) => {
  btn.addEventListener("click", () => {
    document.querySelectorAll(".role-select-btn").forEach(b => b.classList.remove("active"));
    btn.classList.add("active");
  });
});

btnConfirmRole.addEventListener("click", async () => {
  if (!activeUserId) return;
  closeModal("modal-role");
  showLoader(true);

  const selectedRole = document.querySelector(".role-select-btn.active").getAttribute("data-role");

  try {
    const userDocRef = doc(db, "users", activeUserId);
    await updateDoc(userDocRef, {
      role: selectedRole
    });
    showToast(`Role updated to ${selectedRole.toUpperCase()}!`, "check_circle");
  } catch (error) {
    console.error("Failed to update user role:", error);
    showToast("Error updating role: " + error.message, "error");
  } finally {
    showLoader(false);
    activeUserId = null;
  }
});

// 4. Generic Confirmation Modal
function openConfirmModal(action, targetId, message, isDestructive = false) {
  activeConfirmAction = action; // 'cancel' | 'delete'
  activeAuctionId = targetId;

  document.getElementById("confirm-modal-title").innerText = action === "cancel" ? "Cancel Auction?" : "Delete Auction Permanently?";
  document.getElementById("confirm-modal-desc").innerText = message;

  const iconBg = document.getElementById("confirm-modal-icon-bg");
  const icon = document.getElementById("confirm-modal-icon");

  if (isDestructive) {
    iconBg.className = "confirm-icon-wrapper"; // Defaults to red theme
    icon.innerText = "warning";
  } else {
    iconBg.className = "confirm-icon-wrapper warning-type"; // Yellow warning theme
    icon.innerText = "info";
  }

  openModal(elModalConfirm);
}

btnConfirmAction.addEventListener("click", async () => {
  if (!activeAuctionId || !activeConfirmAction) return;
  closeModal("modal-confirm");
  showLoader(true);

  try {
    if (activeConfirmAction === "cancel") {
      const auctionRef = doc(db, "auctions", activeAuctionId);
      await updateDoc(auctionRef, {
        status: "cancelled"
      });
      showToast("Auction cancelled successfully", "check_circle");
    } else if (activeConfirmAction === "delete") {
      const auctionRef = doc(db, "auctions", activeAuctionId);
      await deleteDoc(auctionRef);
      showToast("Auction deleted permanently", "check_circle");
    }
  } catch (error) {
    console.error("Generic confirmation action failed:", error);
    showToast("Failed to perform action: " + error.message, "error");
  } finally {
    showLoader(false);
    activeAuctionId = null;
    activeConfirmAction = null;
  }
});

// ─── HELPER UTILITIES ────────────────────────────────────────────────────────

function showLoader(show) {
  if (show) {
    elLoader.classList.remove("hidden");
  } else {
    elLoader.classList.add("hidden");
  }
}

function showToast(message, iconName = "check_circle") {
  const elToast = document.getElementById("toast");
  const elToastIcon = document.getElementById("toast-icon");
  const elToastMsg = document.getElementById("toast-message");

  elToastIcon.innerText = iconName;
  if (iconName === "error" || iconName === "warning") {
    elToastIcon.className = "material-icons-round toast-icon error";
  } else {
    elToastIcon.className = "material-icons-round toast-icon";
  }

  elToastMsg.innerText = message;
  
  elToast.classList.remove("hidden");
  
  // Clear any existing timeouts if possible, or just hide after 3 seconds
  setTimeout(() => {
    elToast.classList.add("hidden");
  }, 3000);
}

function formatCurrency(val) {
  return new Intl.NumberFormat("en-US", {
    style: "currency",
    currency: "USD",
    minimumFractionDigits: 2
  }).format(val);
}

function escapeHTML(str) {
  if (!str) return "";
  return str.replace(/[&<>'"]/g, 
    tag => ({
      '&': '&amp;',
      '<': '&lt;',
      '>': '&gt;',
      "'": '&#39;',
      '"': '&quot;'
    }[tag] || tag)
  );
}
