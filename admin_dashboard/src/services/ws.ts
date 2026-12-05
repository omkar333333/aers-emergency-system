const WS_BASE = import.meta.env.VITE_WS_BASE_URL || "ws://localhost:8000/api/v1/ws";

export class AdminWebSocketClient {
  private ws: WebSocket | null = null;
  private reconnectTimer: number | null = null;
  private closed = false;
  private attempt = 0;

  connect(
    token: string,
    onEvent: (event: { event: string; data: unknown }) => void,
    onStatus: (connected: boolean) => void
  ): void {
    this.closed = false;
    const open = () => {
      if (this.closed) return;
      const socket = new WebSocket(`${WS_BASE}/admin/monitoring?token=${encodeURIComponent(token)}`);
      this.ws = socket;

      socket.onopen = () => {
        this.attempt = 0;
        onStatus(true);
      };

      socket.onmessage = (msg) => {
        try {
          onEvent(JSON.parse(msg.data));
        } catch {
          // ignore malformed messages
        }
      };

      socket.onclose = () => {
        onStatus(false);
        if (!this.closed) {
          const delay = Math.min(30000, Math.pow(2, this.attempt) * 1000);
          this.attempt += 1;
          this.reconnectTimer = window.setTimeout(open, delay);
        }
      };
    };

    open();
  }

  disconnect(): void {
    this.closed = true;
    if (this.reconnectTimer !== null) {
      clearTimeout(this.reconnectTimer);
    }
    this.ws?.close();
  }
}
