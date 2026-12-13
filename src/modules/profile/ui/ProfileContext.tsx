import { createContext, useContext, type ReactNode } from "react";
import type { ProfileRepo } from "../data/repo.ts";
import type { Profile } from "../domain/profile.ts";
import { useProfile } from "./useProfile.ts";

interface Shared {
  profile: Profile;
  loaded: boolean;
  save: (next: Profile) => Promise<Profile>;
}

const ProfileContext = createContext<Shared | null>(null);

/** Loads the student's profile once, so the account menu and the Home greeting share it. */
export function ProfileProvider({ repo, children }: { repo: ProfileRepo; children: ReactNode }) {
  const value = useProfile(repo);
  return <ProfileContext.Provider value={value}>{children}</ProfileContext.Provider>;
}

/** The shared profile, or null where there is no provider (for example in a test of one screen). */
export function useSharedProfile(): Shared | null {
  return useContext(ProfileContext);
}
