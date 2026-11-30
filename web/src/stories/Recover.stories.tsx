import type { Meta, StoryObj } from "@storybook/react-vite";
import { expect, userEvent } from "storybook/test";
import { AppAt } from "./AppAt";
import { emailVerificationStarted } from "./fixtures";

const meta = {
  title: "Pages/アカウント回復",
  component: AppAt,
  args: { path: "/recover" },
} satisfies Meta<typeof AppAt>;

export default meta;
type Story = StoryObj<typeof meta>;

export const EmailInput: Story = {};

export const CodeInput: Story = {
  parameters: { api: emailVerificationStarted },
  play: async ({ canvas }) => {
    await userEvent.type(
      await canvas.findByLabelText("メールアドレス"),
      "user@example.com",
    );
    await userEvent.click(
      canvas.getByRole("button", { name: "回復メールを送信" }),
    );
    await expect(await canvas.findByLabelText("6 桁コード")).toBeVisible();
  },
};
