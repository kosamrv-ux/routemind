import { create } from "zustand";
import { persist } from "zustand/middleware";
import { tokenStorage } from "@/api/client";
import { httpClient } from "@/api/client";
import type { CurrentUser, AuthTokens } from "@/types";

interface AuthState {
  user: CurrentUser | null;
  isAuthenticated: boolean;
  isLoading: boolean;
  error: string | null;

  login: (email: string, password: string) => Promise<void>;
  logout: () => Promise<void>;
  setUser: (user: CurrentUser) => void;
  clearError: () => void;
}

export const useAuthStore = create<AuthState>()(
  persist(
    (set, get) => ({
      user: null,
      isAuthenticated: false,
      isLoading: false,
      error: null,

      login: async (email: string, password: string) => {
        set({ isLoading: true, error: null });
        try {
          const { data } = await httpClient.post<{
            data: { tokens: AuthTokens; user: CurrentUser };
          }>("/auth/login", { email, password });

          tokenStorage.setTokens(
            data.data.tokens.accessToken,
            data.data.tokens.refreshToken
          );

          set({
            user: data.data.user,
            isAuthenticated: true,
            isLoading: false,
            error: null,
          });
        } catch (error: unknown) {
          const message =
            error instanceof Error ? error.message : "Login failed";
          set({ isLoading: false, error: message, isAuthenticated: false });
          throw error;
        }
      },

      logout: async () => {
        try {
          await httpClient.delete("/auth/logout");
        } catch {
          // Best effort — clear local state regardless
        } finally {
          tokenStorage.clear();
          set({ user: null, isAuthenticated: false, error: null });
        }
      },

      setUser: (user: CurrentUser) => set({ user, isAuthenticated: true }),

      clearError: () => set({ error: null }),
    }),
    {
      name: "routemind-auth",
      partialize: (state) => ({
        user: state.user,
        isAuthenticated: state.isAuthenticated,
      }),
    }
  )
);
