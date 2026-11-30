import type { Meta, StoryObj } from "@storybook/react-vite";
import { expect, userEvent } from "storybook/test";
import { AppAt } from "./AppAt";
import { emailVerificationStarted } from "./fixtures";
import { apiError, pending } from "./mock-api";

const meta = {
  title: "Pages/アカウント作成",
  component: AppAt,
  args: { path: "/sign-up" },
} satisfies Meta<typeof AppAt>;

export default meta;
type Story = StoryObj<typeof meta>;

const submitEmail: Story["play"] = async ({ canvas }) => {
  await userEvent.type(
    await canvas.findByLabelText("メールアドレス"),
    "user@example.com",
  );
  await userEvent.click(
    canvas.getByRole("button", { name: "確認メールを送信" }),
  );
};

export const EmailInput: Story = {};

export const Sending: Story = {
  parameters: { api: { "POST /email-verifications": pending } },
  play: submitEmail,
};

export const RateLimited: Story = {
  parameters: {
    api: {
      "POST /email-verifications": apiError(429, "rate_limited", "", {
        "Retry-After": "60",
      }),
    },
  },
  play: async (context) => {
    await submitEmail(context);
    await expect(await context.canvas.findByRole("alert")).toBeVisible();
  },
};

export const SendFailed: Story = {
  parameters: {
    api: { "POST /email-verifications": apiError(500, "internal_error") },
  },
  play: submitEmail,
};

export const CodeInput: Story = {
  parameters: { api: emailVerificationStarted },
  play: async (context) => {
    await submitEmail(context);
    await expect(
      await context.canvas.findByLabelText("6 桁コード"),
    ).toBeVisible();
  },
};

const submitCode =
  (code: string): Story["play"] =>
  async (context) => {
    await submitEmail(context);
    await userEvent.type(
      await context.canvas.findByLabelText("6 桁コード"),
      code,
    );
    await userEvent.click(
      context.canvas.getByRole("button", { name: "確認する" }),
    );
  };

export const InvalidCode: Story = {
  parameters: {
    api: {
      ...emailVerificationStarted,
      "POST /email-verifications/flow-1/verify": apiError(400, "invalid_code"),
    },
  },
  play: submitCode("000000"),
};

export const DeviceMismatch: Story = {
  parameters: {
    api: {
      ...emailVerificationStarted,
      "POST /email-verifications/flow-1/verify": apiError(
        403,
        "device_mismatch",
      ),
    },
  },
  play: submitCode("123456"),
};

export const FlowExpired: Story = {
  parameters: {
    api: {
      ...emailVerificationStarted,
      "GET /email-verifications/flow-1": {
        body: { id: "flow-1", status: "expired" },
      },
    },
  },
  play: submitEmail,
};

/** メール確認後のパスキー作成ステップ */
export const CreatePasskey: Story = {
  parameters: {
    api: {
      ...emailVerificationStarted,
      "POST /email-verifications/flow-1/verify": {
        body: { status: "verified" },
      },
    },
  },
  play: async (context) => {
    await submitCode("123456")?.(context);
    await expect(
      await context.canvas.findByRole("heading", { name: "パスキーを作成" }),
    ).toBeVisible();
  },
};
