import React, { Component, type ErrorInfo, type ReactNode } from 'react'

interface Props {
  children: ReactNode
  fallback?: ReactNode
  /** Sentry DSN for error reporting (optional, falls back to console). */
  onError?: (error: Error, info: ErrorInfo) => void
}

interface State {
  hasError: boolean
  error: Error | null
  eventId: string | null
}

/**
 * React error boundary that catches rendering errors and reports them
 * to Sentry (when configured). Renders a user-friendly fallback UI.
 *
 * Usage:
 *   <ErrorBoundary>
 *     <FleetMapPage />
 *   </ErrorBoundary>
 *
 * Or with a custom fallback:
 *   <ErrorBoundary fallback={<CustomErrorPage />}>
 *     <RouteDetailPage />
 *   </ErrorBoundary>
 */
export class ErrorBoundary extends Component<Props, State> {
  state: State = { hasError: false, error: null, eventId: null }

  static getDerivedStateFromError(error: Error): Partial<State> {
    return { hasError: true, error }
  }

  componentDidCatch(error: Error, info: ErrorInfo) {
    const { onError } = this.props

    if (onError) {
      onError(error, info)
    } else {
      console.error('[ErrorBoundary] Uncaught rendering error:', error, info)
    }

    // Sentry integration: report to Sentry if available in window scope
    if (typeof window !== 'undefined' && (window as any).Sentry) {
      const sentry = (window as any).Sentry
      sentry.withScope((scope: any) => {
        scope.setExtra('componentStack', info.componentStack)
        const eventId = sentry.captureException(error)
        this.setState({ eventId })
      })
    }
  }

  handleReset = () => {
    this.setState({ hasError: false, error: null, eventId: null })
  }

  render() {
    if (this.state.hasError) {
      if (this.props.fallback) return this.props.fallback

      return (
        <div className="min-h-screen bg-gray-950 flex items-center justify-center px-4">
          <div className="max-w-md w-full text-center">
            <div className="w-16 h-16 mx-auto mb-4 rounded-full bg-red-900/40 flex items-center justify-center">
              <span className="text-2xl">!</span>
            </div>
            <h1 className="text-xl font-semibold text-white mb-2">Something went wrong</h1>
            <p className="text-gray-400 text-sm mb-6">
              An unexpected error occurred. The issue has been reported and our team
              will investigate.
            </p>

            {this.state.error && (
              <details className="mb-6 text-left">
                <summary className="text-xs text-gray-600 cursor-pointer hover:text-gray-500">
                  Technical details
                </summary>
                <pre className="mt-2 bg-gray-900 border border-gray-800 rounded-lg p-3 text-xs text-red-400 overflow-auto max-h-40">
                  {this.state.error.message}
                  {'\n\n'}
                  {this.state.error.stack}
                </pre>
              </details>
            )}

            {this.state.eventId && (
              <p className="text-xs text-gray-600 mb-4">
                Error ID: <span className="font-mono">{this.state.eventId}</span>
              </p>
            )}

            <div className="flex gap-3 justify-center">
              <button
                onClick={this.handleReset}
                className="px-4 py-2 bg-indigo-600 hover:bg-indigo-500 text-white text-sm rounded-lg transition-colors"
              >
                Try again
              </button>
              <button
                onClick={() => (window.location.href = '/dashboard')}
                className="px-4 py-2 bg-gray-800 hover:bg-gray-700 text-white text-sm rounded-lg transition-colors"
              >
                Go to Dashboard
              </button>
            </div>
          </div>
        </div>
      )
    }

    return this.props.children
  }
}

export default ErrorBoundary
