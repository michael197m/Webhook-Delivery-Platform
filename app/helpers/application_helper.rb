# rubocop:disable Metrics/MethodLength, Rails/OutputSafety, Layout/LineLength
module ApplicationHelper
  NAV_ITEMS = [
    { label: "Overview", path: :root_path, icon: :grid, controller: "dashboard" },
    { label: "Shops", path: :shops_path, icon: :store, controller: "shops" },
    { label: "Subscriptions", path: :webhook_subscriptions_path, icon: :link, controller: "webhook_subscriptions" },
    { label: "Events", path: :webhook_events_path, icon: :bolt, controller: "webhook_events" },
    { label: "Deliveries", path: :webhook_deliveries_path, icon: :send, controller: "webhook_deliveries" },
    { label: "Metrics", path: :metrics_path, icon: :chart, controller: "metrics" }
  ].freeze

  def nav_item(item)
    active = controller_name == item[:controller]
    link_to(
      public_send(item[:path]),
      class: class_names("nav-link", active: active),
      aria: { current: ("page" if active) }
    ) do
      safe_join([
        ui_icon(item[:icon]),
        content_tag(:span, item[:label]),
        (content_tag(:span, "", class: "nav-active-dot") if active)
      ].compact)
    end
  end

  def status_badge(status)
    normalized_status = status.to_s.downcase
    content_tag(:span, class: class_names("status-badge", "status-badge--#{normalized_status}")) do
      safe_join([
                  content_tag(:span, "", class: "status-dot", aria: { hidden: true }),
                  normalized_status.humanize
                ])
    end
  end

  def page_header(eyebrow:, title:, description: nil, &block)
    content_tag(:header, class: "page-header") do
      safe_join([
        content_tag(:div, class: "page-header__copy") do
          safe_join([
            content_tag(:p, eyebrow, class: "eyebrow"),
            content_tag(:h1, title),
            (content_tag(:p, description, class: "page-description") if description)
          ].compact)
        end,
        (content_tag(:div, capture(&block), class: "page-actions") if block)
      ].compact)
    end
  end

  def ui_icon(name, size: 20)
    paths = {
      grid: '<rect x="3" y="3" width="7" height="7" rx="2"/><rect x="14" y="3" width="7" height="7" rx="2"/><rect x="3" y="14" width="7" height="7" rx="2"/><rect x="14" y="14" width="7" height="7" rx="2"/>',
      store: '<path d="M3 9l2-5h14l2 5"/><path d="M5 13v7h14v-7"/><path d="M9 20v-5h6v5"/><path d="M3 9a3 3 0 006 0 3 3 0 006 0 3 3 0 006 0"/>',
      link: '<path d="M10 13a5 5 0 007.54.54l2-2a5 5 0 00-7.07-7.07l-1.15 1.15"/><path d="M14 11a5 5 0 00-7.54-.54l-2 2a5 5 0 007.07 7.07l1.14-1.14"/>',
      bolt: '<path d="M13 2L4.5 13H11l-1 9 8.5-11H12l1-9z"/>',
      send: '<path d="M22 2L11 13"/><path d="M22 2l-7 20-4-9-9-4 20-7z"/>',
      chart: '<path d="M4 20V10"/><path d="M10 20V4"/><path d="M16 20v-7"/><path d="M22 20H2"/>',
      plus: '<path d="M12 5v14M5 12h14"/>',
      arrow: '<path d="M5 12h14M13 6l6 6-6 6"/>',
      activity: '<path d="M3 12h4l2.5-7 5 14 2.5-7h4"/>',
      check: '<path d="M20 6L9 17l-5-5"/>',
      clock: '<circle cx="12" cy="12" r="9"/><path d="M12 7v5l3 2"/>',
      alert: '<path d="M12 3L2.5 20h19L12 3z"/><path d="M12 9v4M12 17h.01"/>',
      code: '<path d="M8 9l-3 3 3 3M16 9l3 3-3 3M14 5l-4 14"/>',
      chevron_left: '<path d="M15 18l-6-6 6-6"/>',
      chevron_right: '<path d="M9 18l6-6-6-6"/>',
      edit: '<path d="M12 20h9"/><path d="M16.5 3.5a2.1 2.1 0 013 3L8 18l-4 1 1-4L16.5 3.5z"/>',
      retry: '<path d="M20 7v5h-5"/><path d="M18.5 17a8 8 0 10-1.8-12L20 8"/>',
      x: '<path d="M18 6L6 18M6 6l12 12"/>',
      external: '<path d="M14 3h7v7M10 14L21 3"/><path d="M21 14v6a1 1 0 01-1 1H4a1 1 0 01-1-1V4a1 1 0 011-1h6"/>'
    }

    content_tag(
      :svg,
      paths.fetch(name).html_safe,
      class: "ui-icon",
      width: size,
      height: size,
      viewBox: "0 0 24 24",
      fill: "none",
      stroke: "currentColor",
      "stroke-width": 1.8,
      "stroke-linecap": "round",
      "stroke-linejoin": "round",
      aria: { hidden: true }
    )
  end

  def format_timestamp(timestamp)
    timestamp ? timestamp.strftime("%b %-d, %Y · %-I:%M %p") : "—"
  end
end
# rubocop:enable Metrics/MethodLength, Rails/OutputSafety, Layout/LineLength
