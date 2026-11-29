import {
  bindings,
  defineConfig,
  defineContainer,
  exports,
  triggers,
} from "cf/config";

const WORKER_NAME = "passkey-web";
const RP_ID = "passkey.kantacky.com";

const apiServer = defineContainer({
  name: "passkey-server",
  image: {
    dockerfile: "../server/Containerfile",
    buildContext: "../server",
  },
  instanceType: "basic",
  maxInstances: 2,
  observability: { enabled: true, logs: { enabled: true } },
});

export default defineConfig({
  accountId: "78ddf01d2207d200bf89253d0538e0ce",
  containers: [apiServer],
  worker: {
    name: WORKER_NAME,
    compatibilityDate: "2026-11-27",
    entrypoint: "./worker/index.ts",
    domains: [RP_ID],
    assets: {
      notFoundHandling: "single-page-application",
      runWorkerFirst: ["/api/*", "/.well-known/*"],
    },
    exports: {
      PasskeyServer: exports.durableObject({
        storage: "sqlite",
        container: apiServer,
      }),
      ContainerProxy: exports.worker(),
    },
    triggers: [triggers.scheduled({ schedule: "17 * * * *" })],
    env: {
      ASSETS: bindings.assets(),
      API_RATE_LIMIT: bindings.rateLimit({
        namespace: "1001",
        simple: { limit: 60, period: 60 },
      }),
      PASSKEY_SERVER: bindings.durableObject({
        worker: WORKER_NAME,
        exportName: "PasskeyServer",
      }),
      DB: bindings.d1({
        id: "ce6f5ad5-3e9a-421b-82a3-58b2f4843b00",
        name: "passkey",
      }),
      EMAIL: bindings.sendEmail({
        allowedSenderAddresses: [`no-reply@mail.${RP_ID}`],
      }),
      MAIL_FROM: bindings.text(`no-reply@mail.${RP_ID}`),
      RP_ID: bindings.text(RP_ID),
      APPLE_TEAM_ID: bindings.text("4YP7SQBLYV"),
    },
  },
});
