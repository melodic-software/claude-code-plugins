import { z } from "zod";

export const boardIdSchema = z.string().describe("The board ID");
