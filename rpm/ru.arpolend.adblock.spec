Name:       ru.arpolend.adblock
Summary:    Hosts-based ad blocking helper for Aurora OS
Version:    1.0.0
Release:    7
License:    WTFPL
Source0:    %{name}-%{version}.tar.bz2

BuildRequires: cmake
BuildRequires: pkgconfig(auroraapp)
BuildRequires: pkgconfig(Qt5Quick)
BuildRequires: pkgconfig(Qt5Network)
Requires: aurora-controls

%description
A small Aurora OS application for preparing hosts-based blocking rules.
Rules are applied manually by a device administrator.

%prep
%autosetup

%build
%cmake
if [ -f build.ninja ]; then
    %{__ninja}
else
    %{__make} %{?_smp_mflags}
fi

%install
DESTDIR=%{buildroot} cmake --build . --target install

%files
%{_bindir}/%{name}
%{_datadir}/%{name}/LICENSE
%{_datadir}/%{name}/README.md
%{_datadir}/applications/%{name}.desktop
%{_datadir}/icons/hicolor/scalable/apps/%{name}.svg
%{_datadir}/icons/hicolor/86x86/apps/%{name}.png
%{_datadir}/icons/hicolor/108x108/apps/%{name}.png
%{_datadir}/icons/hicolor/128x128/apps/%{name}.png
%{_datadir}/icons/hicolor/172x172/apps/%{name}.png
