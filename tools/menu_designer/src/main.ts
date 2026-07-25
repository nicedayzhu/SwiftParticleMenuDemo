import { createApp } from "vue";
import { createPinia } from "pinia";
import "element-plus/theme-chalk/dark/css-vars.css";
import "element-plus/es/components/message/style/css";
import "element-plus/es/components/message-box/style/css";
import App from "./App.vue";
import "./styles/studio.css";

try {
  const previewModelUrl =
    "/project/tools/menu_preview/preview_model.js";
  await import(
    /* @vite-ignore */
    previewModelUrl
  );
} catch {
  // PreviewCanvas shows a recoverable state when the shared hit-test model
  // is unavailable.
}

createApp(App)
  .use(createPinia())
  .mount("#app");
