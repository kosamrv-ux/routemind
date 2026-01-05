import React from 'react'
import { Navigate, useLocation } from 'react-router-dom'
import { useAuthStore } from '../store/authStore'

type UserRole = 'super_admin' | 'fleet_admin' | 'dispatcher' | 'driver'

interface ProtectedRouteProps {
  children: React.ReactNode
  /** If provided, only users with one of these roles may access the route. */
  allowedRoles?: UserRole[]
  /** Redirect destination when authentication fails. Defaults to /login. */
  redirectTo?: string
}

/**
 * Wraps a route element to enforce authentication and optional RBAC.
 *
 * Usage:
 *   <Route path="/fleet" element={
 *     <ProtectedRoute allowedRoles={['fleet_admin', 'super_admin']}>
 *       <FleetSettingsPage />
 *     </ProtectedRoute>
 *   } />
 */
export default function ProtectedRoute({
  children,
  allowedRoles,
  redirectTo = '/login',
}: ProtectedRouteProps) {
  const location = useLocation()
  const { user, accessToken } = useAuthStore()

  // Not authenticated at all — send to login, preserving intended destination
  if (!accessToken || !user) {
    return <Navigate to={redirectTo} state={{ from: location }} replace />
  }

  // Authenticated but wrong role
  if (allowedRoles && !allowedRoles.includes(user.role as UserRole)) {
    return <Navigate to="/unauthorized" replace />
  }

  return <>{children}</>
}

/**
 * Minimal page shown when a user is authenticated but lacks the required role.
 */
export function UnauthorizedPage() {
  return (
    <div className="min-h-screen bg-gray-950 flex items-center justify-center">
      <div className="text-center">
        <p className="text-6xl font-bold text-indigo-400">403</p>
        <h1 className="mt-4 text-2xl font-semibold text-white">Access Denied</h1>
        <p className="mt-2 text-gray-400 text-sm">
          You don't have permission to view this page.
        </p>
        <a
          href="/dashboard"
          className="mt-6 inline-block text-indigo-400 hover:text-indigo-300 text-sm underline"
        >
          Go to Dashboard
        </a>
      </div>
    </div>
  )
}
