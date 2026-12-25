import { CalmJobs7b0eAbi, CalmJobs7b0eAddress } from "../contracts";
import { chain } from "../lib/chain";
import { toHex } from "viem";
import type { Action, Field, Snapshot } from "./types";
import { amount, integer, text, walletAddress } from "./types";

export const address = CalmJobs7b0eAddress[chain.id];
export const abi = CalmJobs7b0eAbi;
export const display = {
  "note": "Agree on scope before starting. The poster can cancel before paying, and decides which submission gets the reward. The poster sees the latest three submissions for each visible task. Keep links and notes public-safe.",
  "empty": "Nothing pinned yet. Start with a task someone can finish in an afternoon.",
  "ledger": "Pinned tasks",
  "actionTitle": "Task desk",
  "metricLabels": [
    "Open jobs",
    "Rewards paid"
  ],
  "units": [
    "count",
    "gd"
  ],
  "rowUnit": "gd",
  "states": [
    "Open",
    "Paid",
    "Cancelled",
    "Submission"
  ],
  "mark": "⌖"
};
export function actions(data: Snapshot, account: string): Action[] {
  const result: Action[] = [{ button: "Post funded task", done: "Task posted", method: "postTask",
    fields: [{ key: "title", label: "Title", kind: "text" }, { key: "amount", label: "Amount (G$)", kind: "amount", example: "100" }], args: (v) => [text(v.title), amount(v.amount)], spend: (v) => amount(v.amount) }];
  if (data.metrics[0]) result.push(
    { button: "Submit work", done: "Work submitted", method: "submitWork", fields: [{ key: "id", label: "Record number", kind: "integer", example: "1" },
      { key: "message", label: "Delivery link or note", kind: "text" }],
      args: (v) => [integer(v.id), text(v.message)] },
    { button: "Approve and pay", done: "Work approved and paid", method: "approveWork", fields: [{ key: "id", label: "Record number", kind: "integer", example: "1" }, { key: "person", label: "Recipient wallet", kind: "address", example: "0x…" }],
      args: (v) => [integer(v.id), walletAddress(v.person)], detail: "Only the poster can pay. Check the work with the applicant first." },
    { button: "Cancel my task", done: "Task cancelled and refunded", method: "cancelTask", fields: [{ key: "id", label: "Record number", kind: "integer", example: "1" }], args: (v) => [integer(v.id)] });
  return result;
}
