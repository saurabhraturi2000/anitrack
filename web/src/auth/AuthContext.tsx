import React, {
  createContext,
  useCallback,
  useContext,
  useEffect,
  useMemo,
  useState,
} from 'react';
import {
  buildAuthorizeUrl,
  clearStoredSession,
  consumeOAuthCallback,
  fetchViewer,
  getCachedViewer,
  getStoredSession,
  Viewer,
} from '@/auth/auth';
import { clearAnilistCache } from '@/services/anilist';

type AuthContextValue = {
  loading: boolean;
  isAuthenticated: boolean;
  viewer: Viewer | null;
  authError: string | null;
  login: () => void;
  logout: () => void;
};

const AuthContext = createContext<AuthContextValue | null>(null);

export const AuthProvider: React.FC<React.PropsWithChildren> = ({ children }) => {
  const initialSession = useMemo(() => getStoredSession(), []);
  const initialViewer = useMemo(
    () => (initialSession ? getCachedViewer() : null),
    [initialSession],
  );

  const [loading, setLoading] = useState(!initialViewer && Boolean(initialSession));
  const [viewer, setViewer] = useState<Viewer | null>(initialViewer);
  const [authError, setAuthError] = useState<string | null>(null);

  useEffect(() => {
    const controller = new AbortController();

    const initialize = async () => {
      let callbackConsumed = false;
      try {
        callbackConsumed = Boolean(consumeOAuthCallback());
      } catch (err) {
        clearStoredSession();
        clearAnilistCache();
        setViewer(null);
        setAuthError(err instanceof Error ? err.message : 'OAuth callback failed.');
        setLoading(false);
        return;
      }

      const session = getStoredSession();
      if (!session) {
        setViewer(null);
        setLoading(false);
        return;
      }

      const cached = callbackConsumed ? null : getCachedViewer();
      if (cached) {
        setViewer(cached);
        setLoading(false);
      } else {
        setLoading(true);
      }

      try {
        const me = await fetchViewer(session.accessToken, controller.signal);
        if (!controller.signal.aborted) {
          setViewer(me);
          setAuthError(null);
        }
      } catch (err) {
        if (controller.signal.aborted) return;
        const status = (err as Error & { status?: number })?.status;
        if (status === 401 || status === 403 || !cached) {
          clearStoredSession();
          clearAnilistCache();
          setViewer(null);
          setAuthError(
            err instanceof Error ? err.message : 'Failed to load AniList profile.',
          );
        }
      } finally {
        if (!controller.signal.aborted) {
          setLoading(false);
        }
      }
    };

    void initialize();
    return () => {
      controller.abort();
    };
  }, []);

  const login = useCallback(() => {
    const url = buildAuthorizeUrl();
    window.location.assign(url);
  }, []);

  const logout = useCallback(() => {
    clearStoredSession();
    clearAnilistCache();
    setViewer(null);
    setAuthError(null);
  }, []);

  const value = useMemo<AuthContextValue>(
    () => ({
      loading,
      isAuthenticated: Boolean(viewer),
      viewer,
      authError,
      login,
      logout,
    }),
    [authError, loading, login, logout, viewer],
  );

  return <AuthContext.Provider value={value}>{children}</AuthContext.Provider>;
};

export const useAuth = (): AuthContextValue => {
  const context = useContext(AuthContext);
  if (!context) {
    throw new Error('useAuth must be used inside AuthProvider');
  }
  return context;
};
