import { GlobalRegistrator } from "@happy-dom/global-registrator";

// openapi-fetch は相対 URL で Request を作るため、オリジンを与える
GlobalRegistrator.register({ url: "https://passkey.example.com/" });
(
  globalThis as { IS_REACT_ACT_ENVIRONMENT?: boolean }
).IS_REACT_ACT_ENVIRONMENT = true;
