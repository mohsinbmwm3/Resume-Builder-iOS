import { defineConfig, type Plugin } from "vite";
import react from "@vitejs/plugin-react";

// Production builds only: a strict content security policy limits what injected script could do with the
// sign-in tokens kept in this browser. (Development needs inline scripts for hot reload, so it is skipped.)
const csp = (): Plugin => ({
  name: "csp", apply: "build",
  transformIndexHtml: () => [{
    tag: "meta", injectTo: "head-prepend",
    attrs: {
      "http-equiv": "Content-Security-Policy",
      content: [
        "default-src 'self'", "script-src 'self' https://accounts.google.com", "style-src 'self' 'unsafe-inline' https://accounts.google.com",
        "img-src 'self' data: blob: https://*.googleusercontent.com", "connect-src 'self' https:", "frame-src https://accounts.google.com",
        "object-src 'none'", "base-uri 'none'", "form-action 'none'"
      ].join("; ")
    }
  }]
});

export default defineConfig({ plugins: [react(), csp()], server: { port: 5173 } });
