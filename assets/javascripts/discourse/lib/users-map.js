// Whether this visitor may see the users map. The server checks the same
// (lib/users_map.rb).
export function canSeeUsersMap(siteSettings, currentUser) {
  return Boolean(
    siteSettings.location_users_map &&
    siteSettings.enable_user_directory &&
    (currentUser ||
      (siteSettings.location_users_visible_to_guests &&
        !siteSettings.hide_user_profiles_from_public))
  );
}
