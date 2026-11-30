import type { Meta, StoryObj } from "@storybook/react-vite";
import { expect, userEvent } from "storybook/test";
import { AppAt } from "./AppAt";
import {
  me,
  securityKeyPasskey,
  signedIn,
  syncablePasskey,
  syncedPasskey,
} from "./fixtures";
import { apiError, type MockHandlers, pending } from "./mock-api";

const meta = {
  title: "Pages/パスキー",
  component: AppAt,
  args: { path: "/passkeys" },
} satisfies Meta<typeof AppAt>;

export default meta;
type Story = StoryObj<typeof meta>;

const allPasskeys = [syncedPasskey, syncablePasskey, securityKeyPasskey];

const api = (passkeys: MockHandlers[string], extra: MockHandlers = {}) => ({
  api: { ...signedIn, "GET /passkeys": passkeys, ...extra },
});

export const Loading: Story = { parameters: api(pending) };

export const LoadFailed: Story = {
  parameters: api(apiError(500, "internal_error")),
};

/** パスキーが 1 件だけのときは削除できない */
export const SinglePasskey: Story = {
  parameters: api({ body: { passkeys: [syncedPasskey] } }),
};

/** 同期済み・同期可能・端末限定のパスキーを並べる */
export const MultiplePasskeys: Story = {
  parameters: api({ body: { passkeys: allPasskeys } }),
};

export const RecentlyRecovered: Story = {
  parameters: {
    api: {
      ...signedIn,
      "GET /me": {
        body: {
          ...me,
          recoveredAt: new Date(Date.now() - 3_600_000).toISOString(),
        },
      },
      "GET /passkeys": { body: { passkeys: allPasskeys } },
    },
  },
};

export const RecoveredLongAgo: Story = {
  parameters: {
    api: {
      ...signedIn,
      "GET /me": { body: { ...me, recoveredAt: "2026-01-01T00:00:00Z" } },
      "GET /passkeys": { body: { passkeys: allPasskeys } },
    },
  },
};

export const Renaming: Story = {
  parameters: api({ body: { passkeys: allPasskeys } }),
  play: async ({ canvas }) => {
    const [button] = await canvas.findAllByRole("button", {
      name: "名前を変更",
    });
    await userEvent.click(button);
    await expect(canvas.getByLabelText("パスキー名")).toBeVisible();
  },
};

export const RenameFailed: Story = {
  parameters: api(
    { body: { passkeys: allPasskeys } },
    {
      "PATCH /passkeys/passkey-1": apiError(
        400,
        "invalid_name",
        "名前は 64 文字以内で入力してください。",
      ),
    },
  ),
  play: async ({ canvas }) => {
    const [button] = await canvas.findAllByRole("button", {
      name: "名前を変更",
    });
    await userEvent.click(button);
    await userEvent.click(canvas.getByRole("button", { name: "保存" }));
    await expect(await canvas.findByRole("alert")).toBeVisible();
  },
};

const openDeleteConfirmation: Story["play"] = async ({ canvas }) => {
  const [button] = await canvas.findAllByRole("button", { name: "削除" });
  await userEvent.click(button);
};

export const DeleteConfirmation: Story = {
  parameters: api({ body: { passkeys: allPasskeys } }),
  play: openDeleteConfirmation,
};

export const DeleteRequiresReauthentication: Story = {
  parameters: api(
    { body: { passkeys: allPasskeys } },
    {
      "DELETE /passkeys/passkey-1": apiError(403, "reauthentication_required"),
    },
  ),
  play: async (context) => {
    await openDeleteConfirmation(context);
    await userEvent.click(
      context.canvas.getByRole("button", { name: "パスキーを削除" }),
    );
    await expect(
      await context.canvas.findByRole("heading", {
        name: "続行するには再認証が必要です",
      }),
    ).toBeVisible();
  },
};

export const Deleted: Story = {
  parameters: api(
    { body: { passkeys: allPasskeys } },
    {
      "DELETE /passkeys/passkey-1": {
        body: { allAcceptedCredentialIds: ["passkey-2", "passkey-3"] },
      },
    },
  ),
  play: async (context) => {
    await openDeleteConfirmation(context);
    await userEvent.click(
      context.canvas.getByRole("button", { name: "パスキーを削除" }),
    );
    await expect(
      await context.canvas.findByText(/パスキーを削除しました/u),
    ).toBeVisible();
  },
};

export const AddRequiresReauthentication: Story = {
  parameters: api(
    { body: { passkeys: allPasskeys } },
    {
      "POST /registrations/options": apiError(403, "reauthentication_required"),
    },
  ),
  play: async ({ canvas }) => {
    await userEvent.click(
      await canvas.findByRole("button", { name: "パスキーを追加" }),
    );
  },
};
