import type { Preview } from "@storybook/react-vite";
import { installMockApi, type MockHandlers } from "../src/stories/mock-api";
import "../src/styles.css";

const preview: Preview = {
  parameters: {
    layout: "fullscreen",
  },
  beforeEach: ({ parameters }) => {
    const hash = (parameters.hash as string | undefined) ?? "";
    window.history.replaceState(
      null,
      "",
      window.location.pathname + window.location.search + hash,
    );
    return installMockApi((parameters.api as MockHandlers | undefined) ?? {});
  },
};

export default preview;
