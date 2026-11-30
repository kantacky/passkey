import type { Meta, StoryObj } from "@storybook/react-vite";
import { AppAt } from "./AppAt";
import { recoveryMe, signedIn } from "./fixtures";
import { apiError, pending } from "./mock-api";

const meta = {
  title: "Pages/メールアドレスの確認",
  component: AppAt,
  args: { path: "/verify?flow=flow-1" },
  parameters: { hash: "#token=token-1" },
} satisfies Meta<typeof AppAt>;

export default meta;
type Story = StoryObj<typeof meta>;

const verify = (response: unknown) => ({
  api: { "POST /email-verifications/flow-1/verify": response },
});

export const Verifying: Story = { parameters: verify(pending) };

export const SignUpVerified: Story = {
  parameters: verify({ body: { status: "verified" } }),
};

/** メールアドレス変更の確認後、アカウントページへ移動する */
export const EmailChanged: Story = {
  parameters: {
    api: {
      ...signedIn,
      "POST /email-verifications/flow-1/verify": {
        body: { status: "verified", kind: "normal", email: "new@example.com" },
      },
    },
  },
};

/** 回復の確認後、新しいパスキーの作成へ移動する */
export const RecoveryVerified: Story = {
  parameters: {
    api: {
      "GET /me": { body: recoveryMe },
      "POST /email-verifications/flow-1/verify": {
        body: { status: "verified", kind: "recovery" },
      },
    },
  },
};

export const DeviceMismatch: Story = {
  parameters: verify(apiError(403, "device_mismatch")),
};

export const FlowExpired: Story = {
  parameters: verify(apiError(410, "flow_expired")),
};

export const InvalidLink: Story = {
  parameters: verify(apiError(400, "invalid_code")),
};

export const UnknownError: Story = {
  parameters: verify(apiError(500, "internal_error")),
};

export const MissingToken: Story = {
  args: { path: "/verify" },
  parameters: { hash: "" },
};

export const AppLink: Story = {
  args: { path: "/app/verify?flow=flow-1" },
  parameters: verify({ body: { status: "verified" } }),
};

export const AppLinkMissingToken: Story = {
  args: { path: "/app/verify" },
  parameters: { hash: "" },
};
