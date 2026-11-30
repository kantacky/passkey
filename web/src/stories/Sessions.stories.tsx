import type { Meta, StoryObj } from "@storybook/react-vite";
import { expect, userEvent } from "storybook/test";
import { AppAt } from "./AppAt";
import { currentSession, otherSessions, signedIn } from "./fixtures";
import { apiError, type MockHandlers, pending } from "./mock-api";

const meta = {
  title: "Pages/セッション",
  component: AppAt,
  args: { path: "/sessions" },
} satisfies Meta<typeof AppAt>;

export default meta;
type Story = StoryObj<typeof meta>;

const allSessions = [currentSession, ...otherSessions];

const api = (sessions: MockHandlers[string], extra: MockHandlers = {}) => ({
  api: { ...signedIn, "GET /sessions": sessions, ...extra },
});

export const Loading: Story = { parameters: api(pending) };

export const LoadFailed: Story = {
  parameters: api(apiError(500, "internal_error")),
};

/** 他のセッションがないときは一括サインアウトできない */
export const CurrentOnly: Story = {
  parameters: api({ body: { sessions: [currentSession] } }),
};

export const MultipleSessions: Story = {
  parameters: api({ body: { sessions: allSessions } }),
};

export const Revoked: Story = {
  parameters: api(
    { body: { sessions: allSessions } },
    { "DELETE /sessions/session-2": { status: 204 } },
  ),
  play: async ({ canvas }) => {
    const [button] = await canvas.findAllByRole("button", {
      name: "このセッションを失効",
    });
    await userEvent.click(button);
    await expect(
      await canvas.findByText("セッションを失効しました。"),
    ).toBeVisible();
  },
};

export const RevokeRequiresReauthentication: Story = {
  parameters: api(
    { body: { sessions: allSessions } },
    {
      "POST /sessions/revoke-others": apiError(
        403,
        "reauthentication_required",
      ),
    },
  ),
  play: async ({ canvas }) => {
    const buttons = await canvas.findAllByRole("button", {
      name: "他のセッションをすべてサインアウト",
    });
    await userEvent.click(buttons[buttons.length - 1]);
    await expect(
      await canvas.findByRole("heading", {
        name: "続行するには再認証が必要です",
      }),
    ).toBeVisible();
  },
};

export const RevokeFailed: Story = {
  parameters: api(
    { body: { sessions: allSessions } },
    {
      "DELETE /sessions/session-2": apiError(
        500,
        "internal_error",
        "セッションを失効できませんでした。",
      ),
    },
  ),
  play: async ({ canvas }) => {
    const [button] = await canvas.findAllByRole("button", {
      name: "このセッションを失効",
    });
    await userEvent.click(button);
  },
};
