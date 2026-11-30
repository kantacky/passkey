import type { Meta, StoryObj } from "@storybook/react-vite";
import { AppAt } from "./AppAt";
import { recoveryMe } from "./fixtures";

const meta = {
  title: "Pages/回復後のパスキー作成",
  component: AppAt,
  args: { path: "/create-passkey" },
  parameters: { api: { "GET /me": { body: recoveryMe } } },
} satisfies Meta<typeof AppAt>;

export default meta;
type Story = StoryObj<typeof meta>;

export const Default: Story = {};
