// Reference client for the MiddleSchools realtime idle-sync Worker.
// Framework-free. The PWA and the mobile app implement the same contract:
//
//   1. Visible: one socket, no ping, no polling. The socket is silent
//      until the server sends { type:"changed", domains, cursor }.
//   2. On "changed": delta fetch only the named domains from Pages with
//      the stored cursor, then advance the cursor from the Pages response.
//      Never advance the cursor from the socket message alone.
//   3. On every (re)connect "hello": run one Pages delta catch-up. This is
//      how changes missed while hidden, offline or disconnected are found.
//   4. Hidden (tab hidden, app backgrounded, pagehide): close the socket
//      immediately. No reconnect, no timers, no traffic while hidden.
//      Push (Web Push / FCM) remains the wake-up path when the app is away.
//   5. Visible again: reconnect with a fresh token, then catch-up (rule 3).
//   6. Token expiry: refresh and reconnect shortly before exp, but only
//      while visible. Reconnect backoff is capped and jittered, and the
//      attempt counter resets only after a "hello", never on socket open,
//      so a flapping server cannot cause a tight reconnect loop.
//
// The token travels as a WebSocket subprotocol because browsers cannot set
// headers on a WebSocket. Native clients should prefer the Authorization
// header instead (pass useSubprotocol:false and a WebSocket implementation
// that accepts headers, or adapt connect() to your platform).

const CLOSE_AUTH = 4401;
const CLOSE_REVOKED = 4410;

export class RealtimeClient {
  constructor({
    url,
    getToken, // async () => ({ token, exp }) from Pages, session-authenticated
    onChanged, // async (domains, cursorHint) => void, Pages delta fetch
    onCatchup, // async () => void, full Pages delta catch-up on connect
    onAuthError = () => {},
    documentImpl = typeof document !== "undefined" ? document : null,
    windowImpl = typeof window !== "undefined" ? window : null,
    WebSocketImpl = typeof WebSocket !== "undefined" ? WebSocket : null,
    useSubprotocol = true,
  }) {
    if (!url || !getToken || !onChanged || !onCatchup) {
      throw new Error("url, getToken, onChanged and onCatchup are required");
    }
    this.url = url;
    this.getToken = getToken;
    this.onChanged = onChanged;
    this.onCatchup = onCatchup;
    this.onAuthError = onAuthError;
    this.document = documentImpl;
    this.window = windowImpl;
    this.WebSocketImpl = WebSocketImpl;
    this.useSubprotocol = useSubprotocol;

    this.socket = null;
    this.socketId = null; // send with writes so Pages can exclude this socket
    this.started = false;
    this.attempts = 0;
    this.authFailures = 0;
    this.reconnectTimer = null;
    this.refreshTimer = null;
    this.boundVisibility = () => this.onVisibilityChange();
    this.boundPageHide = () => this.closeSocket("hidden");
    this.boundOnline = () => {
      if (this.isVisible()) this.connect();
    };
  }

  isVisible() {
    if (!this.document) return true; // Native: app lifecycle calls start/stop.
    return this.document.visibilityState !== "hidden";
  }

  start() {
    if (this.started) return;
    this.started = true;
    this.document?.addEventListener("visibilitychange", this.boundVisibility);
    this.window?.addEventListener("pagehide", this.boundPageHide);
    this.window?.addEventListener("online", this.boundOnline);
    if (this.isVisible()) this.connect();
  }

  stop() {
    this.started = false;
    this.document?.removeEventListener("visibilitychange", this.boundVisibility);
    this.window?.removeEventListener("pagehide", this.boundPageHide);
    this.window?.removeEventListener("online", this.boundOnline);
    this.clearTimers();
    this.closeSocket("stopped");
  }

  onVisibilityChange() {
    if (!this.started) return;
    if (this.isVisible()) {
      this.attempts = 0;
      this.connect();
    } else {
      // Hidden close: the core idle rule. Nothing runs while hidden.
      this.clearTimers();
      this.closeSocket("hidden");
    }
  }

  clearTimers() {
    if (this.reconnectTimer) clearTimeout(this.reconnectTimer);
    if (this.refreshTimer) clearTimeout(this.refreshTimer);
    this.reconnectTimer = null;
    this.refreshTimer = null;
  }

  closeSocket(reason) {
    const socket = this.socket;
    this.socket = null;
    this.socketId = null;
    if (socket && socket.readyState <= 1) {
      try {
        socket.close(1000, reason);
      } catch {
        // Already closing.
      }
    }
  }

  async connect() {
    if (!this.started || !this.isVisible() || this.socket) return;
    let tokenInfo;
    try {
      tokenInfo = await this.getToken();
    } catch {
      this.scheduleReconnect();
      return;
    }
    if (!this.started || !this.isVisible() || this.socket) return;

    const protocols = this.useSubprotocol ? ["ms-realtime-v1", `token.${tokenInfo.token}`] : undefined;
    const socket = new this.WebSocketImpl(this.url, protocols);
    this.socket = socket;

    socket.onmessage = (event) => {
      let message;
      try {
        message = JSON.parse(event.data);
      } catch {
        return;
      }
      if (message.type === "hello") {
        this.attempts = 0;
        this.authFailures = 0;
        this.socketId = message.socketId || null;
        this.scheduleTokenRefresh(message.exp);
        // Rule 3: catch up from Pages, once per connect.
        Promise.resolve(this.onCatchup()).catch(() => {});
      } else if (message.type === "changed") {
        Promise.resolve(this.onChanged(message.domains || [], message.cursor ?? null)).catch(() => {});
      }
    };

    socket.onclose = (event) => {
      if (this.socket === socket) {
        this.socket = null;
        this.socketId = null;
      }
      if (!this.started || !this.isVisible()) return; // Hidden: stay closed.
      if (event.code === CLOSE_AUTH || event.code === CLOSE_REVOKED) {
        // Fresh token on the next attempt (getToken is called per connect).
        // Two auth closes in a row means something is wrong with the
        // account or the minting endpoint: stop instead of looping.
        this.authFailures++;
        if (this.authFailures >= 2) {
          this.onAuthError(event.code);
          return;
        }
      }
      this.scheduleReconnect();
    };

    socket.onerror = () => {
      // onclose follows and owns reconnect logic.
    };
  }

  scheduleTokenRefresh(expSeconds) {
    if (this.refreshTimer) clearTimeout(this.refreshTimer);
    if (!expSeconds) return;
    const msUntilRefresh = expSeconds * 1000 - Date.now() - 30_000;
    if (msUntilRefresh <= 0) return;
    this.refreshTimer = setTimeout(() => {
      this.refreshTimer = null;
      if (!this.started || !this.isVisible()) return;
      // Close and reconnect with a fresh token. The hello catch-up covers
      // anything that changed in the gap.
      this.closeSocket("token-refresh");
      this.connect();
    }, msUntilRefresh);
  }

  scheduleReconnect() {
    if (this.reconnectTimer || !this.started || !this.isVisible()) return;
    this.attempts++;
    const base = Math.min(30_000, 1000 * 2 ** Math.min(this.attempts - 1, 5));
    const delay = base / 2 + Math.random() * (base / 2); // jitter, 0.5x to 1x
    this.reconnectTimer = setTimeout(() => {
      this.reconnectTimer = null;
      this.connect();
    }, delay);
  }
}
