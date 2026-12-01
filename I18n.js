// I18n.js — Pure, Qt-free internationalisation module for orbital.gdrive.
// Canonical default language: English ('en').
// Localised language: Brazilian Portuguese ('pt') when ORBITAL_LANG starts with "pt".

var LOCALE_OVERRIDE_ENV = "ORBITAL_LANG";

function detectLocale() {
  var lang = "";
  if (typeof Quickshell !== "undefined" && Quickshell.env) {
    lang = Quickshell.env(LOCALE_OVERRIDE_ENV) || "";
  } else if (typeof process !== "undefined" && process.env) {
    lang = process.env[LOCALE_OVERRIDE_ENV] || "";
  }
  return String(lang).toLowerCase().indexOf("pt") === 0 ? "pt" : "en";
}

function normalizeLocale(locale) {
  var raw = locale || detectLocale();
  return String(raw).toLowerCase().indexOf("pt") === 0 ? "pt" : "en";
}

var pt = {
  // Macro status badges
  "SYNCED": "SINCRONIZADO",
  "SYNCING": "SINCRONIZANDO",
  "WARNING": "ATENÇÃO",
  "ERROR": "ERRO",
  "PAUSED": "PAUSADO",
  "NEVER RUN": "NUNCA EXECUTOU",
  "NOT CONFIGURED": "NÃO CONFIGURADO",
  "UNAVAILABLE": "INDISPONÍVEL",

  // Unit state labels
  "Ok": "Ok",
  "Syncing": "Sincronizando",
  "Warning": "Atenção",
  "Error": "Erro",
  "Paused": "Pausado",
  "Never": "Nunca",
  "Not configured": "Não configurado",
  "Unavailable": "Indisponível",

  // Bar tooltips
  "Google Drive: Synced": "Google Drive: Sincronizado",
  "Google Drive: Syncing...": "Google Drive: Sincronizando…",
  "Google Drive: Warning": "Google Drive: Atenção",
  "Google Drive: Error": "Google Drive: Erro",
  "Google Drive: Paused (until %s)": "Google Drive: Pausado (até %s)",
  "Google Drive: Paused": "Google Drive: Pausado",
  "Google Drive: Never synced": "Google Drive: Nunca sincronizado",
  "Google Drive: Not configured": "Google Drive: Não configurado",
  "Google Drive: Status unavailable": "Google Drive: Estado indisponível",

  // Header & metadata
  "GOOGLE DRIVE": "GOOGLE DRIVE",
  "Updated %s · %s": "Atualizado %s · %s",
  "Updated %s": "Atualizado %s",
  "Timer active": "Agendamento ativo",
  "Timer inactive": "Agendamento inativo",
  "Paused until %s (%s left)": "Pausado até %s (restam %s)",
  "Paused until %s": "Pausado até %s",
  "Refresh status": "Atualizar estado",
  "Refreshing...": "Atualizando…",
  "Status command unavailable": "Comando de estado indisponível",
  "Could not read status from gdrive-status (%s).": "Não foi possível ler o estado de gdrive-status (%s).",
  "Waiting for initial status...": "Aguardando primeira leitura…",
  "Future schema version (v%d); some fields may not be displayed.": "Versão futura do esquema (v%d); alguns campos podem não aparecer.",
  "No systemd units configured": "Nenhuma unit systemd configurada",
  "Nothing configured yet": "Nada configurado ainda",
  "No sync, export, or backup systemd user units were found. Configure ~/.config/gdrive-status.conf or follow the setup guide to get started.": "Nenhuma unit systemd de usuário (sync, export ou backup) foi encontrada. Configure ~/.config/gdrive-status.conf ou siga o guia de configuração para começar.",
  "Open setup guide": "Abrir guia de configuração",
  "Could not open setup guide.": "Não foi possível abrir o guia de configuração.",

  // Sections
  "DRIVE SYNC": "SINCRONIZAÇÃO DO DRIVE",
  "DOCS EXPORT": "EXPORTAÇÃO DE DOCS",
  "OFFSITE BACKUP": "BACKUP OFFSITE CIFRADO",
  "SPACE & FOLDERS": "ESPAÇO E PASTAS",
  "RECENT LOG": "LOG RECENTE",

  // Drive Sync fields
  "Last run": "Última execução",
  "Next run": "Próxima execução",
  "Result": "Resultado",
  "Success": "Sucesso",
  "Failed (exit %d)": "Falhou (código %d)",
  "Running": "Em execução",
  "Transferred": "Transferidos",
  "Deleted": "Apagados",
  "Conflicts": "Conflitos",
  "Errors": "Erros",
  "Timer": "Agendamento",
  "Active": "Ativo",
  "Inactive": "Inativo",
  "No sync run recorded": "Nenhuma sincronização registrada",

  // Docs Export fields
  "Exported files": "Arquivos exportados",
  "Export size": "Tamanho exportado",
  "No export run recorded": "Nenhuma exportação registrada",
  "%d file": "%d arquivo",
  "%d files": "%d arquivos",

  // Offsite Backup fields
  "Postgres dumps": "Dumps Postgres",
  "ai-memory archives": "Arquivos ai-memory",
  ".env sent": ".env enviados",
  ".env failed": ".env com falha",
  "Failed stages": "Etapas com falha",
  "Remote size": "Tamanho remoto",
  "Cache expired / unavailable": "Cache expirado / indisponível",
  "No backup run recorded": "Nenhum backup registrado",
  "None": "Nenhuma",

  // Space & Folders
  "Local Drive folder": "Pasta local do Drive",
  "Exported Docs folder": "Pasta de Docs exportados",
  "Disk (%s)": "Disco (%s)",
  "%s free of %s (%s used)": "%s livres de %s (%s usado)",
  "Open folder": "Abrir pasta",
  "Open local Drive folder": "Abrir pasta local do Drive",
  "Open exported Docs folder": "Abrir pasta de Docs exportados",

  // Recent Log
  "No recent log entries.": "Nenhum evento recente no log.",
  "%d line": "%d linha",
  "%d lines": "%d linhas",
  "Showing up to %d redacted entries": "Mostrando até %d linhas recentes já redigidas",

  // Actions & feedback
  "Sync now": "Sincronizar agora",
  "Starting sync...": "Iniciando sincronização…",
  "Pause": "Pausar",
  "Pausing...": "Pausando…",
  "Resume": "Retomar",
  "Resuming...": "Retomando…",
  "Pause duration": "Duração da pausa",
  "1h": "1h",
  "24h": "24h",
  "7d": "7d",
  "Sync started.": "Sincronização iniciada.",
  "Sync already running.": "Sincronização já está em execução.",
  "Busy: another sync or backup holds the lock.": "Ocupado: outra sincronização ou backup está em execução.",
  "Sync paused for %s.": "Sincronização pausada por %s.",
  "Sync resumed.": "Sincronização retomada.",
  "Action timed out.": "Tempo esgotado ao executar a ação.",
  "Action failed: %s": "Falha na ação: %s",
  "Action failed (exit %d).": "Falha na ação (código %d).",
  "Invalid response from gdrive-status.": "Resposta inválida do gdrive-status.",
  "Command not found: gdrive-status": "Comando não encontrado: gdrive-status",
  "Status check timed out.": "Tempo esgotado ao consultar o estado.",
  "Status check exited with code %d.": "Consulta de estado terminou com código %d.",
  "Invalid JSON from gdrive-status.": "JSON inválido retornado por gdrive-status.",
  "Could not open folder.": "Não foi possível abrir a pasta.",

  // Relative & formatted dates/durations
  "now": "agora",
  "%ss ago": "há %ss",
  "%sm ago": "há %sm",
  "%sh ago": "há %sh",
  "%sd ago": "há %sd",
  "in %s": "em %s",
  "Today %s": "Hoje %s",
  "Tomorrow %s": "Amanhã %s",
  "Yesterday %s": "Ontem %s",
  "N/D": "N/D"
};

function format(template, params) {
  if (params === undefined || params === null) return String(template);
  var args = Array.isArray(params) ? params : [params];
  var idx = 0;
  return String(template).replace(/%[sd]/g, function() {
    return idx < args.length ? String(args[idx++]) : "";
  });
}

function t(key, params, localeOverride) {
  var loc = normalizeLocale(localeOverride);
  var str = String(key);
  if (loc === "pt" && pt && typeof pt[key] === "string") {
    str = pt[key];
  }
  if (params !== undefined && params !== null) {
    return format(str, params);
  }
  return str;
}

function isSingular(n, loc) {
  var count = Math.abs(Number(n));
  if (loc === "pt") return count === 0 || count === 1;
  return count === 1;
}

function tn(n, singularKey, pluralKey, params, localeOverride) {
  var loc = normalizeLocale(localeOverride);
  return t(isSingular(n, loc) ? singularKey : pluralKey, params, loc);
}

if (typeof module !== "undefined" && module.exports) {
  module.exports = {
    LOCALE_OVERRIDE_ENV: LOCALE_OVERRIDE_ENV,
    detectLocale: detectLocale,
    normalizeLocale: normalizeLocale,
    format: format,
    t: t,
    tn: tn,
    pt: pt
  };
}
