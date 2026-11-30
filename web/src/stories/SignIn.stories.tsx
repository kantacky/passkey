import type { Meta, StoryObj } from "@storybook/react-vite";
import { AppAt } from "./AppAt";

const meta = {
  title: "Pages/サインイン",
  component: AppAt,
  args: { path: "/sign-in" },
} satisfies Meta<typeof AppAt>;

export default meta;
type Story = StoryObj<typeof meta>;

export const Default: Story = {};

/** サインインしていない状態で認証が必要なページを開くとサインインへ移動する */
export const RedirectFromAuthenticated: Story = {
  args: { path: "/passkeys" },
  parameters: {
    api: {
      "GET /me": { status: 401, body: { error: { code: "unauthenticated" } } },
    },
  },
};
