import { Outlet, NavLink, useNavigate } from "react-router-dom";
import { useAuthStore } from "@/store/authStore";
import { useFleetStore } from "@/store/fleetStore";
import clsx from "clsx";

const NAV_ITEMS = [
  { to: "/dashboard", label: "Dashboard", icon: "▦" },
  { to: "/map", label: "Live Map", icon: "◎" },
  { to: "/routes", label: "Routes", icon: "⇢" },
  { to: "/vehicles", label: "Vehicles", icon: "◻" },
  { to: "/drivers", label: "Drivers", icon: "◉" },
];

export default function AppLayout() {
  const user = useAuthStore((s) => s.user);
  const logout = useAuthStore((s) => s.logout);
  const channelStatus = useFleetStore((s) => s.channelStatus);
  const alertCount = useFleetStore((s) => s.alerts.length);
  const navigate = useNavigate();

  const handleLogout = async () => {
    await logout();
    navigate("/login");
  };

  return (
    <div className="flex h-screen bg-gray-50 overflow-hidden">
      {/* Sidebar */}
      <aside className="w-56 bg-gray-900 flex flex-col flex-shrink-0">
        {/* Logo */}
        <div className="px-5 py-5 border-b border-gray-800">
          <div className="flex items-center gap-2.5">
            <div className="w-8 h-8 bg-blue-500 rounded-lg flex items-center justify-center">
              <span className="text-white font-bold text-sm">R</span>
            </div>
            <span className="text-white font-bold text-lg">RouteMind</span>
          </div>
        </div>

        {/* Nav items */}
        <nav className="flex-1 px-3 py-4 space-y-1">
          {NAV_ITEMS.map((item) => (
            <NavLink
              key={item.to}
              to={item.to}
              className={({ isActive }) =>
                clsx(
                  "flex items-center gap-3 px-3 py-2.5 rounded-lg text-sm font-medium transition-colors",
                  isActive
                    ? "bg-blue-600 text-white"
                    : "text-gray-400 hover:text-white hover:bg-gray-800"
                )
              }
            >
              <span className="text-lg leading-none">{item.icon}</span>
              {item.label}
            </NavLink>
          ))}
        </nav>

        {/* Bottom: connection status + user */}
        <div className="px-4 py-4 border-t border-gray-800 space-y-3">
          {/* WebSocket status */}
          <div className="flex items-center gap-2">
            <span
              className={clsx("w-2 h-2 rounded-full flex-shrink-0", {
                "bg-green-400 animate-pulse": channelStatus === "connected",
                "bg-yellow-400 animate-pulse": channelStatus === "connecting",
                "bg-red-400": channelStatus === "disconnected" || channelStatus === "error",
              })}
            />
            <span className="text-xs text-gray-400 truncate">
              {channelStatus === "connected" ? "Live" : channelStatus}
            </span>
            {alertCount > 0 && (
              <span className="ml-auto bg-red-500 text-white text-xs font-bold rounded-full w-5 h-5 flex items-center justify-center flex-shrink-0">
                {alertCount}
              </span>
            )}
          </div>

          {/* User */}
          {user && (
            <div className="flex items-center gap-2">
              <div className="w-7 h-7 rounded-full bg-blue-600 text-white text-xs font-bold flex items-center justify-center flex-shrink-0">
                {user.firstName[0]}{user.lastName[0]}
              </div>
              <div className="flex-1 min-w-0">
                <p className="text-xs font-medium text-white truncate">
                  {user.firstName} {user.lastName}
                </p>
                <p className="text-xs text-gray-500 truncate capitalize">{user.role.replace("_", " ")}</p>
              </div>
              <button
                onClick={handleLogout}
                className="text-gray-500 hover:text-gray-300 text-xs transition-colors"
                title="Sign out"
              >
                ⎋
              </button>
            </div>
          )}
        </div>
      </aside>

      {/* Main content */}
      <main className="flex-1 overflow-auto">
        <Outlet />
      </main>
    </div>
  );
}
