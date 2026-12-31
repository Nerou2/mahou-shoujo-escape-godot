package org.junnyhui.progress;

import java.util.regex.Matcher;
import java.util.regex.Pattern;

/** Version 1 has no path, payload, permission, or file-descriptor fields. */
final class Wire {
    static final String REQUEST = "org.junnyhui.progress.REQUEST";
    static final String RESPONSE = "org.junnyhui.progress.RESPONSE";
    static final String COMPONENT = "org.junnyhui.progress.RequestActivity";
    static final String GAME = "0.05";
    static final String CAPABILITIES = "{\"methods\":[\"get_capabilities\",\"get_game_info\",\"import_progress\",\"export_progress\"]}";
    private static final String FIELD = "\"([a-z_]{1,16})\"\\s*:\\s*(\"[A-Za-z0-9_]{1,64}\"|[0-9]{1,6})";
    private static final Pattern FRAME = Pattern.compile("\\s*\\{\\s*" + FIELD + "\\s*,\\s*" + FIELD
            + "\\s*,\\s*" + FIELD + "\\s*\\}\\s*");

    final String id, method, error;

    private Wire(String id, String method, String error) {
        this.id = id;
        this.method = method;
        this.error = error;
    }

    static Wire parse(String raw) {
        Wire bad = new Wire("", "", "invalid");
        if (raw == null) return bad;
        if (raw.length() > 2048) return new Wire("", "", "too_large");
        Matcher frame = FRAME.matcher(raw);
        if (!frame.matches()) return bad;
        String id = null, method = null, version = null;
        for (int i = 1; i <= 5; i += 2) {
            String key = frame.group(i), value = frame.group(i + 1);
            if (key.equals("protocol")) {
                if (version != null || !value.matches("0|[1-9][0-9]*")) return bad;
                version = value;
                continue;
            }
            if (value.charAt(0) != '"') return bad;
            value = value.substring(1, value.length() - 1);
            if (key.equals("id") && id == null && value.matches("[A-Za-z_][A-Za-z0-9_]{7,63}")) {
                id = value;
            } else if (key.equals("method") && method == null) {
                method = value;
            } else {
                return bad;
            }
        }
        if (id == null || method == null || version == null) return bad;
        if (!version.equals("1")) return new Wire(id, "", "unsupported_version");
        switch (method) {
            case "get_capabilities":
            case "get_game_info":
            case "import_progress":
            case "export_progress":
                return new Wire(id, method, null);
            default:
                return new Wire(id, "", "unsupported_method");
        }
    }

    boolean transfer() {
        return method.equals("import_progress") || method.equals("export_progress");
    }

    String request() {
        return "{\"protocol\":1,\"id\":\"" + id + "\",\"method\":\"" + method + "\"}";
    }

    String result(String status) {
        String data = "{}";
        switch (status) {
            case "ok":
                if (method.equals("get_capabilities")) data = CAPABILITIES;
                if (method.equals("get_game_info")) data = "{\"game\":\"" + GAME + "\"}";
                break;
            case "busy":
            case "invalid":
            case "cancelled":
            case "unsupported_version":
            case "unsupported_method":
            case "duplicate":
            case "too_large":
            case "package_missing":
            case "timeout":
                break;
            default:
                status = "failed";
        }
        return "{\"protocol\":1,\"id\":\"" + id + "\",\"status\":\"" + status + "\",\"data\":" + data + "}";
    }
}
