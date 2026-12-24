import SwiftUI

struct OwletMonitorView: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Baby monitor")
                        .font(.largeTitle.weight(.semibold))
                    Text("Your Owlet devices, in one place.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }

                deviceCard(
                    title: "Dream Sock",
                    subtitle: "Sleep and wellness readings",
                    symbol: "heart.text.square",
                    tint: Color(red: 0.88, green: 0.92, blue: 0.98),
                    status: "Not connected"
                ) {
                    Label("Live readings aren't available yet", systemImage: "info.circle")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Text("OttoTracker does not currently have an authorized connection to retrieve Dream Sock readings. Connect and monitor your sock in the Owlet app in the meantime.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                deviceCard(
                    title: "Dream Sight",
                    subtitle: "Camera and room view",
                    symbol: "video",
                    tint: Color(red: 0.91, green: 0.93, blue: 0.89),
                    status: "Managed in Owlet"
                ) {
                    Text("Camera video and camera controls are not available inside OttoTracker. Use the Owlet app for the live camera feed and alerts.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    Link(destination: URL(string: "https://owletcare.com")!) {
                        Label("Visit Owlet", systemImage: "arrow.up.right")
                            .font(.subheadline.weight(.semibold))
                    }
                }

                VStack(alignment: .leading, spacing: 8) {
                    Label("Important safety note", systemImage: "exclamationmark.shield")
                        .font(.headline)
                    Text("OttoTracker is not a medical device and does not monitor your baby in the background. Do not use this screen for emergency alerts or to make medical decisions. Keep using the Owlet app and Base Station as directed, and always follow safe-sleep guidance.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.background, in: RoundedRectangle(cornerRadius: 16))
            }
            .padding(16)
        }
        .background(Color(uiColor: .systemGroupedBackground))
        .navigationTitle("Baby monitor")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func deviceCard<Content: View>(
        title: String,
        subtitle: String,
        symbol: String,
        tint: Color,
        status: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                Image(systemName: symbol)
                    .font(.system(size: 23, weight: .semibold))
                    .foregroundStyle(.primary)
                    .frame(width: 48, height: 48)
                    .background(.white.opacity(0.8), in: RoundedRectangle(cornerRadius: 14))
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).font(.headline)
                    Text(subtitle).font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
            }
            HStack(spacing: 6) {
                Circle()
                    .fill(Color.orange)
                    .frame(width: 8, height: 8)
                Text(status)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            content()
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(tint, in: RoundedRectangle(cornerRadius: 20))
    }
}
