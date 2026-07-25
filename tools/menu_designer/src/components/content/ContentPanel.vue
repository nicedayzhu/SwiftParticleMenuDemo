<script setup lang="ts">
import InteractiveMenuEditor from "./InteractiveMenuEditor.vue";
import InformationRowsEditor from "./InformationRowsEditor.vue";
import { useDesignerStore } from "../../stores/designer";

const designer = useDesignerStore();
</script>

<template>
  <InteractiveMenuEditor
    v-if="designer.project?.activeView === 'interactive'"
  />
  <InformationRowsEditor v-else />
</template>
