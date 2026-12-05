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

export const DeleteRequiresReauthentication: Story = {
  parameters: {
    api: {
      ...signedIn,
      "DELETE /me": apiError(403, "reauthentication_required"),
    },
  },
  play: async ({ canvas }) => {
    await userEvent.click(
      await canvas.findByRole("button", { name: "アカウントを削除" }),
    );
    await expect(
      await canvas.findByRole("heading", {
        name: "続行するには本人確認が必要です",
      }),
    ).toBeVisible();
    await expect(
      canvas.getByRole("button", { name: "確認コードを送信" }),
    ).toBeVisible();
  },
};

export const EmailChangeStartsWithReauthentication: Story = {
  play: async ({ canvas }) => {
    await userEvent.click(
      await canvas.findByRole("button", { name: "本人確認して変更を始める" }),
    );
    await expect(
      canvas.getByRole("button", { name: "確認コードを送信" }),
    ).toBeVisible();
  },
};
