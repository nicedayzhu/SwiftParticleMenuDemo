import { defineConfig } from "vite";
import vue from "@vitejs/plugin-vue";
import Components from "unplugin-vue-components/vite";
import { ElementPlusResolver } from "unplugin-vue-components/resolvers";

export default defineConfig({
  plugins: [
    vue(),
    Components({
      dts: "src/components.d.ts",
      resolvers: [ElementPlusResolver({ importStyle: "css" })]
    })
  ],
  server: {
    strictPort: true,
    proxy: {
      "/api": "http://127.0.0.1:41738",
      "/project": "http://127.0.0.1:41738"
    }
  },
  build: {
    outDir: "dist",
    sourcemap: false,
    target: "es2022",
    chunkSizeWarningLimit: 600
  }
});
