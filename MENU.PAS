Unit Menu;
{-----------------------------
Horizontal menu across the top of the screen

Each menu is a table of options, so adding an option is
a line in the table plus handling its action in GAMEMIND.PAS

There are two kinds of menu:
  Option menus (primary, Sort, Filter, Run) show their options on the
    first row, with help for the highlighted one on the second row
  Choosers (Theme, and a Filter value e.g. Filter > Sound) keep the menu
    they came from on the first row and list the choices on the second.
    Left and right preview each choice, Enter keeps it and Esc puts back
    what was there before, both going back to the menu they came from
------------------------------}

{ --------- interface -------- }
interface
uses
    Games;

const
  { Horizontal menus }
  MenuPrimary = 0;
  MenuSort = 1;
  MenuFilter = 2;
  MenuTheme = 3; { Themes from THEMES.TXT, listed on the second row }
  MenuRun = 4;   { Game or setup program, for games with a setup program }
  MenuValues = 5; { Values of ChoosingField e.g. Sound, listed on the second row }
  { Position of options in the primary menu, to return to from a sub-menu }
  PrimaryRunIndex = 0;
  PrimaryFilterIndex = 1;
  PrimarySortIndex = 2;
  PrimaryAddIndex = 3;
  PrimaryThemeIndex = 7;

type
  { What a horizontal menu option does when Enter is pressed }
  TMenuAction = (maRun, maFilterMenu, maSortMenu, maAdd, maEdit, maDelete, maRescan, maTheme, maExit,
                 maSortName, maSortDeveloper, maSortYear, maSortGenre, maSortType,
                 maSortTimesPlayed, maSortTimePlayed,
                 maFilterType, maFilterValue, maFilterClear,
                 maThemeChoose, maValueChoose,
                 maRunGame, maRunSetup);

  TMenuItem = record
    Caption: string[10];
    Hint: string[78];
    Action: TMenuAction;
  end;

var
  hMenu:byte;   { Which horizontal menu is shown }
  hIndex:integer; { Highlighted option within that menu }
  ChoosingField:TValueField; { Field whose values MenuValues lists }

procedure GetMenuItem(menu:byte; index:integer; var item:TMenuItem);
function FilterMenuField(index:integer):TValueField;
function MenuItemEnabled(menu:byte; index:integer):boolean;
procedure CheckMenuEnabled;
procedure renderHorizonalMenu;
procedure changeHorizonalMenu(movement:shortint);
procedure showMenu(menu:byte; index:integer);

{ --------- implementation --------- }
implementation
uses
    Crt,
    Utility,
    Prefs,
    Screen,
    Themes,
    ListView;

const
  PrimaryMenu: array[0..8] of TMenuItem = (
    (Caption:'Run'; Hint:'Run highlighted game'; Action:maRun),
    (Caption:'Filter'; Hint:'Filter games by name, type, sound or video - or just start typing'; Action:maFilterMenu),
    (Caption:'Sort'; Hint:'Name, Developer, Year, Genre, Type, Played, Playtime'; Action:maSortMenu),
    (Caption:'Add'; Hint:'Add a game from a directory GameMinder doesn''t list yet (Ins)'; Action:maAdd),
    (Caption:'Edit'; Hint:'Edit the highlighted game''s details'; Action:maEdit),
    (Caption:'Delete'; Hint:'Remove the highlighted game from GameMinder - its files are kept (Del)'; Action:maDelete),
    (Caption:'Rescan'; Hint:'Scan for games again, to pick up new or changed games'; Action:maRescan),
    (Caption:'Theme'; Hint:''; Action:maTheme), { Hint shows the current theme }
    (Caption:'Exit'; Hint:'Exit to DOS'; Action:maExit));

  { Same order as TSortMode, so the current sort can be highlighted }
  SortMenu: array[0..6] of TMenuItem = (
    (Caption:'Name'; Hint:'Sort by name ascending'; Action:maSortName),
    (Caption:'Developer'; Hint:'Sort by developer ascending'; Action:maSortDeveloper),
    (Caption:'Year'; Hint:'Sort by year ascending'; Action:maSortYear),
    (Caption:'Genre'; Hint:'Sort by genre ascending'; Action:maSortGenre),
    (Caption:'Type'; Hint:'Sort by type e.g. Demo, Full, Shareware'; Action:maSortType),
    (Caption:'Played'; Hint:'Sort by times played, most played first'; Action:maSortTimesPlayed),
    (Caption:'Playtime'; Hint:'Sort by total time played, longest first'; Action:maSortTimePlayed));

  { Sound to Type are in the same order as TValueField, see FilterMenuField.
    Their hints come from FieldHint }
  FilterMenu: array[0..5] of TMenuItem = (
    (Caption:'Filter'; Hint:'Type to filter games by name or type, Backspace to edit'; Action:maFilterType),
    (Caption:'Sound'; Hint:''; Action:maFilterValue),
    (Caption:'Video'; Hint:''; Action:maFilterValue),
    (Caption:'Genre'; Hint:''; Action:maFilterValue),
    (Caption:'Type'; Hint:''; Action:maFilterValue),
    (Caption:'Clear'; Hint:'Clear the typed filter and any Sound, Video, Genre or Type filter'; Action:maFilterClear));

  RunMenu: array[0..1] of TMenuItem = (
    (Caption:'Game'; Hint:'Run highlighted game'; Action:maRunGame),
    (Caption:'Setup'; Hint:''; Action:maRunSetup)); { Hint shows the setup program }

function MenuCount(menu:byte):integer;
begin
  case menu of
    MenuSort: MenuCount := 7;
    MenuFilter: MenuCount := 6;
    MenuTheme: MenuCount := ThemeCount;
    MenuRun: MenuCount := 2;
    MenuValues: MenuCount := ValueCount(ChoosingField);
  else
    MenuCount := 9;
  end;
end;

procedure GetMenuItem(menu:byte; index:integer; var item:TMenuItem);
begin
  case menu of
    MenuSort: item := SortMenu[index];
    MenuFilter: item := FilterMenu[index];
    MenuRun: item := RunMenu[index];
    MenuTheme, MenuValues: begin { Choices are drawn by renderChoiceRow }
      item.Caption := '';
      item.Hint := '';
      if ( menu = MenuTheme ) then item.Action := maThemeChoose else item.Action := maValueChoose;
    end;
  else
    item := PrimaryMenu[index];
  end;
end;

{ Field a Filter menu option filters by, vfNone for Filter and Clear }
function FilterMenuField(index:integer):TValueField;
begin
  if ( index >= ord(vfSound) ) and ( index <= ord(vfType) ) then
    FilterMenuField := TValueField(index)
  else
    FilterMenuField := vfNone;
end;

{ With no games, only the options that can add or find some, Theme and Exit work.
  Sound, Video, Genre and Type need a game with a value for them }
function MenuItemEnabled(menu:byte; index:integer):boolean;
var
  item:TMenuItem;
begin
  MenuItemEnabled := true;
  if ( menu = MenuFilter ) and ( FilterMenuField(index) <> vfNone ) then
    MenuItemEnabled := ValueCount(FilterMenuField(index)) > 0;
  if ( GameCount > 0 ) then exit;

  if ( menu = MenuSort ) or ( menu = MenuFilter ) or ( menu = MenuRun ) or ( menu = MenuValues ) then
    MenuItemEnabled := false
  else if ( menu = MenuPrimary ) then begin
    GetMenuItem(menu, index, item);
    MenuItemEnabled := item.Action in [maAdd, maRescan, maTheme, maExit];
  end;
end;

{ Help for Sound, Video, Genre or Type in the Filter menu }
function FieldHint(field:TValueField):string;
var
  what:string;
begin
  if ( ValueCount(field) = 0 ) then begin
    FieldHint := 'No games have a ' + LowerStr(ValueFieldName(field)) + ': line yet - add one with Edit';
    exit;
  end;
  if ( ValueFilterField = field ) then begin
    FieldHint := 'Showing ' + ValueFilterText + ' - Enter to choose another';
    exit;
  end;

  case field of
    vfSound: what := 'sound card or MIDI device';
    vfVideo: what := 'graphics card';
    vfGenre: what := 'genre';
  else
    what := 'type e.g. Full, Shareware';
  end;
  FieldHint := 'Show games by ' + what + ' - ' + ConvertToString(ValueCount(field)) +
    ' found, Enter to choose';
end;

{ Move off an option that no longer works, e.g. after the last game is removed }
procedure CheckMenuEnabled;
begin
  if ( hMenu = MenuTheme ) then exit;
  if ( GameCount > 0 ) then begin
    { e.g. the last game with a sound: line was removed }
    if ( hMenu = MenuValues ) and ( hIndex >= MenuCount(MenuValues) ) then
      showMenu(MenuFilter, ord(ChoosingField));
    if ( hMenu = MenuFilter ) and not MenuItemEnabled(hMenu, hIndex) then
      showMenu(MenuFilter, 0);
    exit;
  end;
  if not MenuItemEnabled(hMenu, hIndex) then showMenu(MenuPrimary, PrimaryAddIndex);
end;

procedure setMenuColours(highlighted:boolean);
begin
  if highlighted then begin
    TextColor(ColorHorizonalMenuHighlightText);
    TextBackground(ColorHorizonalMenuHighlightBackground);
  end
  else begin
    TextColor(ColorHorizontalMenuPrimaryText);
    TextBackground(ColorBackground);
  end;
end;

{ Text of a choice on the second row - a theme, or a value with its number of games }
function ChoiceText(index:integer):string;
begin
  if ( hMenu = MenuTheme ) then
    ChoiceText := ThemeName(index + 1)
  else
    ChoiceText := ValueCaption(ChoosingField, index) + ' (' +
      ConvertToString(ValueGames(ChoosingField, index)) + ')';
end;

{ A chooser's choices across the second row, scrolled so the highlighted one
  is shown, with arrows at the ends when there are more than fit }
procedure renderChoiceRow;
const
  ArrowLeft = #17;
  ArrowRight = #16;
var
  first,i,width,room,count:integer;
  text:string;
begin
  gotoxy(1,2);
  setMenuColours(false);
  drawBlanks(columns);
  count := MenuCount(hMenu);
  if ( count = 0 ) then exit;

  { Leave room for the arrows: 2 columns each side }
  room := columns - 4;

  { Width of the choices from first to the highlighted one, with 2 space spacers }
  first := 0;
  width := 0;
  for i := 0 to hIndex do
    inc(width, length(ChoiceText(i)) + 2);
  while ( width > room ) and ( first < hIndex ) do begin
    dec(width, length(ChoiceText(first)) + 2);
    inc(first);
  end;

  gotoxy(1,2);
  width := 0;
  if ( first > 0 ) then begin
    TextColor(ColorHintText);
    write(ArrowLeft, ' ');
    width := 2;
  end;

  i := first;
  while ( i < count ) do begin
    text := ChoiceText(i);
    { Stop when it won't fit, keeping room for the right arrow unless it's the last }
    if ( i < count - 1 ) and ( width + length(text) > columns - 2 ) then break;
    if ( i = count - 1 ) and ( width + length(text) > columns ) then break;
    setMenuColours(i = hIndex);
    write(text);
    inc(width, length(text));
    if ( width + 2 <= columns ) then begin
      setMenuColours(false);
      write('  '); { Spacer }
      inc(width, 2);
    end;
    inc(i);
  end;

  if ( i < count ) then begin
    setMenuColours(false);
    TextColor(ColorHintText);
    gotoxy(columns - 1, 2);
    write(' ', ArrowRight);
  end;
end;

{ Render the horizonal menu that appears at the top of the scren }
procedure renderHorizonalMenu;
var
  i,menu,index:byte;
  item:TMenuItem;
begin
  { Choosers keep the menu they came from on the first row }
  menu := hMenu;
  index := hIndex;
  if ( hMenu = MenuTheme ) then begin
    menu := MenuPrimary;
    index := PrimaryThemeIndex;
  end
  else if ( hMenu = MenuValues ) then begin
    menu := MenuFilter;
    index := ord(ChoosingField);
  end;

  { Clear }
  gotoxy(1,1);
  TextColor(ColorHorizontalMenuPrimaryText);
  TextBackground(ColorBackground);
  drawBlanks(columns);

  { Primary nav }
  gotoxy(1,1);

  for i := 0 to MenuCount(menu) - 1 do begin
    GetMenuItem(menu, i, item);
    setMenuColours(i = index);
    if not MenuItemEnabled(menu, i) then TextColor(DisabledColor);
    write(item.Caption);

    TextColor(ColorText);
    TextBackground(ColorBackground);
    write('  '); { Spacer }
  end;

  { Secondary nav - describe highlighted option, or list a chooser's choices }
  if ( hMenu = MenuTheme ) or ( hMenu = MenuValues ) then
    renderChoiceRow
  else begin
    GetMenuItem(hMenu, hIndex, item);
    if ( item.Action = maTheme ) then begin
      if ( ThemeCount = 0 ) then
        item.Hint := 'No themes found - add them to ' + ThemesFileName
      else if ( CurrentTheme = 0 ) then
        item.Hint := 'Using Color settings - Enter to choose a theme'
      else
        item.Hint := 'Theme: ' + ThemeName(CurrentTheme) + ' - Enter to choose a theme';
    end
    else if ( item.Action = maRun ) and HasSetup(HighlightedGame) then
      item.Hint := 'Run highlighted game, or its setup program'
    else if ( item.Action = maRunSetup ) and HasSetup(HighlightedGame) then
      item.Hint := 'Run ' + PStr(HighlightedGame^.Setup) + ' to choose sound, video and controls'
    else if ( item.Action = maFilterValue ) then
      item.Hint := FieldHint(FilterMenuField(hIndex));
    gotoxy(1,2);
    TextColor(ColorHintText);
    TextBackground(ColorBackground);
    write(PadRight(item.Hint, columns));
  end;

  { Application name }
  gotoxy(columns - length(ApplicationName) + 1, 1);
  TextColor(ColorHorizonalMenuHighlightText);
  TextBackground(ColorHorizonalMenuHighlightBackground);
  write(ApplicationName);
end;

{ Change selected horizonal menu option, looping round and skipping
  options that don't work without games }
procedure changeHorizonalMenu(movement:shortint);
var
  desired:integer;
  tries:byte;
begin
  desired := hIndex;
  tries := 0;
  repeat
    desired := desired + movement;
    if ( desired < 0 ) then desired := MenuCount(hMenu) - 1;
    if ( desired >= MenuCount(hMenu) ) then desired := 0;
    inc(tries);
  until MenuItemEnabled(hMenu, desired) or ( tries >= MenuCount(hMenu) );
  hIndex := desired;
end;

procedure showMenu(menu:byte; index:integer);
begin
  hMenu := menu;
  hIndex := index;
end;

begin
  ChoosingField := vfNone;
  showMenu(MenuPrimary, 0);
end.
