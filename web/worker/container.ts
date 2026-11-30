import { Container } from "@cloudflare/containers";
import {
  type EmailSender,
  handleD1Request,
  handleMailRequest,
} from "./bindings";

export interface ContainerEnv {
  DB: D1Database;
  EMAIL: EmailSender;
  MAIL_FROM: string;
  RP_ID: string;
}

export const D1_HOST = "d1.internal";
export const MAIL_HOST = "mail.internal";
/**
 * Swift API server running as a Cloudflare Container.
 *
 * The container has no Internet access. Its only outbound calls are to `d1.internal` and
 * `mail.internal`, which the Worker intercepts and serves with the D1 and Email bindings.
 */
export class PasskeyServer extends Container<ContainerEnv> {
  defaultPort = 8080;
  sleepAfter = "15m";
  enableInternet = false;
  pingEndpoint = "localhost/internal/ping";

  constructor(ctx: DurableObjectState, env: ContainerEnv) {
    super(ctx, env);
    this.envVars = {
      RP_ID: env.RP_ID,
      ORIGIN: `https://${env.RP_ID}`,
      D1_ENDPOINT: `http://${D1_HOST}/batch`,
      MAIL_ENDPOINT: `http://${MAIL_HOST}/send`,
    };
  }
}

// Assign after the class body: a `static outboundByHost = …` field is a [[Define]] under
// `useDefineForClassFields`, which shadows Container's setter and never registers the handlers,
// so ContainerProxy answers every intercepted request with 520.
PasskeyServer.outboundByHost = {
  [D1_HOST]: (request: Request, env: ContainerEnv) =>
    handleD1Request(request, env.DB),
  [MAIL_HOST]: (request: Request, env: ContainerEnv) =>
    handleMailRequest(request, env),
};
