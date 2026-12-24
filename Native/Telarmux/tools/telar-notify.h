/* Included only in the private macOS build of tmux's input.c. Observe
 * complete desktop and lifecycle OSCs. No content is forwarded or saved. */
/* libnotify cannot reliably post from the forked tmux server. Use tmux's
 * own job lifecycle, an absolute executable and fixed arguments, no shell. */
static int telar_queued;

static void
telar_wake(__unused int fd, __unused short events, __unused void *data)
{
	char *argv[] = { "/usr/bin/notifyutil", "-z", "0", "-p", "cl.telarmux.events" };

	telar_queued = 0;
	job_run(NULL, 5, argv, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 0, -1, -1);
}

/* OSC 7501 describes the current foreground activity. Match complete
 * fields only, without retaining the application name or any extra text. */
static const char *
telar_state(const char *s)
{
	char fields[4097], *rest = fields, *part;
	const char *state = NULL, *reason = NULL;
	int child = 0, opencode = 0;
	size_t len = strcspn(s, "\a\033");

	if (len >= sizeof fields)
		return (NULL);
	memcpy(fields, s, len);
	fields[len] = '\0';
	while ((part = strsep(&rest, ":")) != NULL) {
		if (strncmp(part, "state=", 6) == 0)
			state = part + 6;
		else if (strncmp(part, "kind=", 5) == 0)
			reason = part + 5;
		else if (strcmp(part, "app=opencode") == 0)
			opencode = 1;
		else if (strncmp(part, "id=", 3) == 0 && part[3] != '\0')
			child = 1;
	}
	/* OpenCode emits a summary plus a record per child. A child's
	 * clear must not erase a different session's outstanding prompt. */
	if (state == NULL || (child && (opencode || strcmp(state, "clear") == 0)))
		return (NULL);
	if (strcmp(state, "working") == 0)
		return ("working");
	if (strcmp(state, "done") == 0)
		return ("done");
	if (strcmp(state, "blocked") == 0) {
		if (reason != NULL && strcmp(reason, "permission") == 0)
			return ("permission");
		if (reason != NULL && strcmp(reason, "question") == 0)
			return ("question");
		return ("attention");
	}
	if (strcmp(state, "error") == 0)
		return ("attention");
	if (strcmp(state, "idle") == 0 || strcmp(state, "clear") == 0)
		return ("idle");
	return (NULL);
}

static const char *
telar_kind(const char *s)
{
	const char *body;
	int codex = 0;

	if (strncmp(s, "7501;", 5) == 0)
		return (telar_state(s + 5));
	if (strncmp(s, "777;notify;", 11) == 0) {
		s += 11;
		codex = strncmp(s, "Codex;", 6) == 0;
		body = strchr(s, ';');
		if (body == NULL)
			return (NULL);
		body++;
	} else if (strncmp(s, "9;", 2) == 0) {
		body = s + 2;
		/* OSC 9;N;... includes progress updates, not desktop alerts. */
		if (isdigit((unsigned char)body[0]) && body[1] == ';')
			return (NULL);
	} else
		return (NULL);
	if (*body == '\0' || *body == '\a' || *body == '\033')
		return (NULL);
	if (strncmp(body, "Approval requested", 18) == 0 ||
	    strncmp(body, "Codex wants to edit ", 20) == 0 ||
	    strncmp(body, "Permission required", 19) == 0)
		return ("permission");
	else if (strncmp(body, "Question:", 9) == 0 ||
	    strncmp(body, "Plan mode prompt:", 17) == 0)
		return ("question");
	else if (codex || strncmp(body, "Agent turn complete", 19) == 0)
		return ("done");
	return ("notice");
}

static void
telar_notify(struct window_pane *wp, const char *s)
{
	const char *kind;
	struct timeval now, delay = { 0, 150000 };

	if (wp == NULL || (kind = telar_kind(s)) == NULL)
		return;
	gettimeofday(&now, NULL);
	options_set_string(wp->options, "@telar-event", 0, "%s:%lld%06ld",
	    kind, (long long)now.tv_sec, (long)now.tv_usec);
	if (!telar_queued && event_once(-1, EV_TIMEOUT, telar_wake, NULL, &delay) == 0)
		telar_queued = 1;
}
