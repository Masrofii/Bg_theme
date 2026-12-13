import { defineConfig } from "vite";
import react from "@vitejs/plugin-react";
import { resolve } from "node:path";

// Standalone config used only for visual regression captures against the real
// dev API. It is not used for the packaged application.
export default defineConfig({
  plugins: [react()],
  resolve: {
    alias: { "@": resolve(__dirname, "src") },
  },
  server: {
    port: 1421,
    strictPort: true,
    host: "127.0.0.1",
  },
});
