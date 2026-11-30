import type { Meta, StoryObj } from "@storybook/react-vite";
import { expect, userEvent } from "storybook/test";
import { AppAt } from "./AppAt";
import { signedIn } from "./fixtures";
import { apiError } from "./mock-api";

const meta = {
  title: "Pages/アカウント",
  component: AppAt,
  args: { path: "/account" },
  parameters: { api: signedIn },
} satisfies Meta<typeof AppAt>;

export default meta;
type Story = StoryObj<typeof meta>;

export const Default: Story = {};

export const DeleteEmailMismatch: Story = {
  play: async ({ canvas }) => {
    await userEvent.type(
      await canvas.findByLabelText("確認のためメールアドレスを再入力"),
      "other@example.com",
    );
    await userEvent.click(
      canvas.getByRole("button", { name: "アカウントを削除" }),
    );
    await expect(await canvas.findByRole("alert")).toBeVisible();
  },
};

export const DeleteRequiresReauthentication: Story = {
  parameters: {
    api: {
      ...signedIn,
      "DELETE /me": apiError(403, "reauthentication_required"),
    },
  },
  play: async ({ canvas }) => {
    await userEvent.type(
      await canvas.findByLabelText("確認のためメールアドレスを再入力"),
      "user@example.com",
    );
    await userEvent.click(
      canvas.getByRole("button", { name: "アカウントを削除" }),
    );
    await expect(
      await canvas.findByRole("heading", {
        name: "続行するには再認証が必要です",
      }),
    ).toBeVisible();
  },
};
