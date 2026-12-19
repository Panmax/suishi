import SwiftUI
import AppKit

struct ReminderButton: View {
    @ObservedObject var model: AppModel
    @ObservedObject var reminders: Reminders
    let day: YMD

    private func settings() {
        reminders.dismissHint()
        model.reminderSettings = true
        model.overlay = .settings
    }

    var body: some View {
        let key = day.key
        let future = day > model.today
        let eligible = reminders.includes(key)
        let quiet = reminders.muted.contains(key)
        let hasText = !(model.note(day)?.t.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true)
        if hasText && (future || eligible) {
            if !reminders.enabled && reminders.hint == key {
                chip("开启提醒", "bell", action: settings)
                    .onAppear { reminders.sawHint() }
                    .onDisappear { reminders.dismissHint() }
            } else if reminders.enabled {
                if reminders.blocked {
                    chip("未授权", "bell.slash", action: settings)
                } else if model.hasPendingText(key) {
                    Text(model.localIssue == nil ? "保存中" : "未保存")
                        .font(.system(size: 11)).foregroundStyle(T.mute)
                } else if eligible {
                    let ready = reminders.confirmed.contains(key)
                    let failed = reminders.failed.contains(key)
                    let state = quiet ? "不提醒" : failed ? "未安排" : ready ? reminders.time : "待安排"
                    let action = quiet ? "恢复当天提醒" : "仅关闭当天提醒"
                    chip(state, quiet ? "bell.slash" : "bell", quiet: quiet) { reminders.toggleMute(key) }
                        .accessibilityLabel("\(day.m)月\(day.d)日 \(state)，\(action)")
                        .help("\(action)（仅此 Mac）")
                }
            }
        }
    }

    private func chip(_ text: String, _ icon: String, quiet: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(text, systemImage: icon).labelStyle(.titleAndIcon)
                .font(.system(size: 11)).monospacedDigit().fixedSize()
                .foregroundStyle(quiet ? T.ink2 : T.red)
                .padding(.horizontal, 6).frame(height: 19)
                .background(RoundedRectangle(cornerRadius: 6).fill(quiet ? T.work : T.redSoft))
                .contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
}

struct ReminderSettings: View {
    @ObservedObject var reminders: Reminders
    var unavailable: Bool
    static let anchor = "reminder-settings"

    private var time: Binding<Date> {
        Binding(get: {
            // Bind the time picker to a stable date rather than today’s DST transition.
            Reminder.fire(YMD(2024, 1, 15), minutes: reminders.minutes) ?? Date()
        }, set: {
            let parts = Calendar(identifier: .gregorian).dateComponents([.hour, .minute], from: $0)
            reminders.changeTime(parts.hour! * 60 + parts.minute!)
        })
    }

    private func hint(_ text: String) -> some View {
        Text(text).font(.system(size: 10.5)).foregroundStyle(T.ink2)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("备忘当天提醒").font(.system(size: 13))
                    hint("仅此 Mac · 包括已有的未来文字记录")
                }
                Toggle("备忘当天提醒", isOn: Binding(get: { reminders.active }, set: {
                    if $0 { reminders.enable() } else { reminders.disable() }
                })).labelsHidden().toggleStyle(SealToggle())
                    .disabled(reminders.asking || (reminders.enabled && reminders.permission == .denied))
            }
            if reminders.asking {
                hint("正在申请通知权限…")
            } else if (reminders.enabled || reminders.hasAlarms) && reminders.blocked {
                hint("系统通知未开启，记录仍会保存。")
                HStack {
                    if reminders.permission == .denied {
                        TextButton(title: "打开系统通知设置", color: T.red, size: 12) {
                            let link = "x-apple.systempreferences:com.apple.Notifications-Settings.extension"
                            NSWorkspace.shared.open(URL(string: link)!)
                        }
                    }
                    Spacer()
                    if reminders.enabled { TextButton(title: "关闭备忘提醒", size: 12) { reminders.disable() } }
                }
            } else if reminders.enabled || reminders.hasAlarms {
                HStack {
                    Text(reminders.hasAlarms ? "提醒时间 · 含纪念日" : "提醒时间").font(.system(size: 12))
                    Spacer()
                    DatePicker("提醒时间", selection: time, displayedComponents: .hourAndMinute)
                        .labelsHidden().datePickerStyle(.field).controlSize(.small)
                }
                if reminders.hasAlarms {
                    hint("关闭上方开关只影响备忘。纪念日名称始终隐藏。")
                    hint("按年预排三次，按月和周预排十二次。岁时运行时自动补入。")
                }
                if reminders.enabled {
                    HStack {
                        Text("通知内容").font(.system(size: 12))
                        Spacer()
                        Picker("通知内容", selection: Binding(get: { reminders.showsText }, set: reminders.changePreview)) {
                            Text("只提醒").tag(false)
                            Text("原文首行").tag(true)
                        }.labelsHidden().pickerStyle(.segmented).fixedSize()
                    }
                    if reminders.showsText { hint("首行可能出现在锁屏或共享屏幕上。") }
                    if unavailable { hint("记录暂时无法读取，原提醒可能仍生效。") }
                    else if let day = reminders.next.flatMap(YMD.init(key:)) {
                        hint("下次提醒 · \(day.y)年\(day.m)月\(day.d)日 \(reminders.time)（当地时间）")
                    } else if reminders.issue == nil {
                        hint(reminders.busy ? "正在核对提醒…" : "暂无待发提醒")
                    }
                    if reminders.waiting > 0 {
                        hint("还有 \(reminders.waiting) 天待安排。岁时运行时按日期依次补入，请保持应用运行。")
                    }
                }
            } else {
                hint("每天 \(reminders.time)，\(reminders.showsText ? "显示原文首行" : "只显示日期")。纯颜色标记不提醒。")
            }
            if let issue = reminders.issue {
                TextButton(title: issue + " · 重试", color: T.red, size: 11) { reminders.retry() }
            }
        }.padding(.vertical, 9)
    }
}
