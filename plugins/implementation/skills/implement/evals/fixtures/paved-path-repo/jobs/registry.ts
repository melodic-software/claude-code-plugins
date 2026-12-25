import { cleanupSessions } from "./cleanup-sessions";
import type { Job } from "./job";

export const jobs: Job[] = [cleanupSessions];
