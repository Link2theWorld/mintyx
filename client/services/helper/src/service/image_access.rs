use crate::service::owner::same_sid;

use anyhow::{bail, Result};
use std::path::Path;

const SYSTEM: &str = "S-1-5-18";
const ADMINISTRATORS: &str = "S-1-5-32-544";
const TRUSTED_INSTALLER: &str = "S-1-5-80-956008885-3418522649-1831038044-1853292631-2271478464";

const FILE_WRITE_DATA: u32 = 0x0002;
const FILE_APPEND_DATA: u32 = 0x0004;
const FILE_WRITE_EA: u32 = 0x0010;
const FILE_DELETE_CHILD: u32 = 0x0040;
const FILE_WRITE_ATTRIBUTES: u32 = 0x0100;
const DELETE: u32 = 0x0001_0000;
const WRITE_DAC: u32 = 0x0004_0000;
const WRITE_OWNER: u32 = 0x0008_0000;
const GENERIC_ALL: u32 = 0x1000_0000;
const GENERIC_WRITE: u32 = 0x4000_0000;

/// Where a path component sits relative to the Helper the service manager starts.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Place {
    Image,
    /// Windows looks here for a DLL before the system folder, so a file added
    /// here runs as SYSTEM too.
    Folder,
    /// A folder above can only be swapped by moving it or an entry in it, and
    /// every signed-in account may add folders to the root of a drive.
    Above,
}

impl Place {
    fn swapping_rights(self) -> u32 {
        match self {
            Place::Image | Place::Folder => {
                FILE_WRITE_DATA
                    | FILE_APPEND_DATA
                    | FILE_WRITE_EA
                    | FILE_WRITE_ATTRIBUTES
                    | FILE_DELETE_CHILD
                    | DELETE
                    | WRITE_DAC
                    | WRITE_OWNER
                    | GENERIC_WRITE
                    | GENERIC_ALL
            }
            Place::Above => FILE_DELETE_CHILD | DELETE | WRITE_DAC | WRITE_OWNER | GENERIC_ALL,
        }
    }
}

pub fn places(image: &Path) -> impl Iterator<Item = (Place, &Path)> {
    image
        .ancestors()
        .filter(|path| !path.as_os_str().is_empty())
        .enumerate()
        .map(|(depth, path)| {
            let place = match depth {
                0 => Place::Image,
                1 => Place::Folder,
                _ => Place::Above,
            };
            (place, path)
        })
}

pub fn dir_places(folder: &Path) -> impl Iterator<Item = (Place, &Path)> {
    folder
        .ancestors()
        .filter(|path| !path.as_os_str().is_empty())
        .enumerate()
        .map(|(depth, path)| {
            let place = match depth {
                0 => Place::Folder,
                _ => Place::Above,
            };
            (place, path)
        })
}

/// An entry that allows; entries that only deny never let anyone in.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Grant {
    pub sid: String,
    pub mask: u32,
    pub inherit_only: bool,
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Security {
    pub owner: String,
    /// `None` is a null DACL, which allows every account everything.
    pub grants: Option<Vec<Grant>>,
}

pub fn ensure_only_trusted_writers(place: Place, security: &Security) -> Result<()> {
    let trusted = |sid: &str| {
        [SYSTEM, ADMINISTRATORS, TRUSTED_INSTALLER]
            .iter()
            .any(|trusted| same_sid(sid, trusted))
    };
    if !trusted(&security.owner) {
        bail!("{} owns it", security.owner);
    }
    let Some(grants) = &security.grants else {
        bail!("it has no access list, so every account may change it");
    };
    let rights = place.swapping_rights();
    if let Some(grant) = grants
        .iter()
        .find(|grant| !grant.inherit_only && grant.mask & rights != 0 && !trusted(&grant.sid))
    {
        bail!("{} may change it", grant.sid);
    }
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;

    const OWNER: &str = "S-1-5-21-1004336348-1177238915-682003330-1001";
    const OTHER_USER: &str = "S-1-5-21-1004336348-1177238915-682003330-1002";
    const SYSTEM: &str = "S-1-5-18";
    const ADMINISTRATORS: &str = "S-1-5-32-544";
    const TRUSTED_INSTALLER: &str =
        "S-1-5-80-956008885-3418522649-1831038044-1853292631-2271478464";
    const USERS: &str = "S-1-5-32-545";
    const AUTHENTICATED_USERS: &str = "S-1-5-11";
    const EVERYONE: &str = "S-1-1-0";
    const CREATOR_OWNER: &str = "S-1-3-0";
    const ALL_APPLICATION_PACKAGES: &str = "S-1-15-2-1";

    const FULL_CONTROL: u32 = 0x001f_01ff;
    const MODIFY: u32 = 0x0013_01bf;
    const READ_EXECUTE: u32 = 0x0012_00a9;
    const ADD_FILE: u32 = 0x0002;
    const ADD_SUBDIRECTORY: u32 = 0x0004;
    const DELETE_CHILD: u32 = 0x0040;
    const GENERIC_ALL: u32 = 0x1000_0000;
    const GENERIC_WRITE: u32 = 0x4000_0000;
    const GENERIC_READ_EXECUTE: u32 = 0xa000_0000;

    fn grant(sid: &str, mask: u32) -> Grant {
        Grant {
            sid: sid.to_string(),
            mask,
            inherit_only: false,
        }
    }

    fn for_children(sid: &str, mask: u32) -> Grant {
        Grant {
            inherit_only: true,
            ..grant(sid, mask)
        }
    }

    fn owned_by(owner: &str, grants: Vec<Grant>) -> Security {
        Security {
            owner: owner.to_string(),
            grants: Some(grants),
        }
    }

    fn allows(place: Place, security: &Security) -> bool {
        ensure_only_trusted_writers(place, security).is_ok()
    }

    /// `C:\`, which lets every signed-in account add a folder.
    fn drive_root() -> Security {
        owned_by(
            TRUSTED_INSTALLER,
            vec![
                grant(ADMINISTRATORS, FULL_CONTROL),
                grant(SYSTEM, FULL_CONTROL),
                grant(USERS, READ_EXECUTE),
                for_children(AUTHENTICATED_USERS, MODIFY),
                grant(AUTHENTICATED_USERS, ADD_SUBDIRECTORY),
            ],
        )
    }

    /// A folder made at the root of a drive keeps what the root hands down.
    fn inherited_from_drive_root(owner: &str) -> Security {
        owned_by(
            owner,
            vec![
                grant(ADMINISTRATORS, FULL_CONTROL),
                grant(SYSTEM, FULL_CONTROL),
                grant(USERS, READ_EXECUTE),
                grant(AUTHENTICATED_USERS, MODIFY),
            ],
        )
    }

    #[test]
    fn accepts_the_helper_installed_in_program_files() {
        let program_files = owned_by(
            TRUSTED_INSTALLER,
            vec![
                grant(TRUSTED_INSTALLER, FULL_CONTROL),
                for_children(TRUSTED_INSTALLER, GENERIC_ALL),
                grant(SYSTEM, MODIFY),
                for_children(SYSTEM, GENERIC_ALL),
                grant(ADMINISTRATORS, MODIFY),
                for_children(ADMINISTRATORS, GENERIC_ALL),
                grant(USERS, READ_EXECUTE),
                for_children(USERS, GENERIC_READ_EXECUTE),
                for_children(CREATOR_OWNER, GENERIC_ALL),
                grant(ALL_APPLICATION_PACKAGES, READ_EXECUTE),
            ],
        );
        let installed = owned_by(
            ADMINISTRATORS,
            vec![
                grant(SYSTEM, FULL_CONTROL),
                grant(ADMINISTRATORS, FULL_CONTROL),
                grant(USERS, READ_EXECUTE),
                for_children(CREATOR_OWNER, GENERIC_ALL),
                grant(ALL_APPLICATION_PACKAGES, READ_EXECUTE),
            ],
        );

        assert!(allows(Place::Image, &installed));
        assert!(allows(Place::Folder, &installed));
        assert!(allows(Place::Folder, &program_files));
        assert!(allows(Place::Above, &program_files));
        assert!(!allows(Place::Folder, &drive_root()));
        assert!(allows(Place::Above, &drive_root()));
    }

    #[test]
    fn refuses_a_helper_unpacked_into_a_folder_at_the_root_of_a_drive() {
        let unpacked = inherited_from_drive_root(OWNER);

        assert!(!allows(Place::Image, &unpacked));
        assert!(!allows(Place::Folder, &unpacked));
        assert!(!allows(Place::Above, &unpacked));
    }

    #[test]
    fn names_the_account_that_could_swap_the_helper() {
        let error =
            ensure_only_trusted_writers(Place::Image, &inherited_from_drive_root(ADMINISTRATORS))
                .unwrap_err();

        assert!(error.to_string().contains(AUTHENTICATED_USERS), "{error}");
    }

    #[test]
    fn refuses_a_copy_its_owner_can_change() {
        let downloads = owned_by(
            OWNER,
            vec![
                grant(SYSTEM, FULL_CONTROL),
                grant(ADMINISTRATORS, FULL_CONTROL),
                grant(OWNER, FULL_CONTROL),
            ],
        );

        let image_err = ensure_only_trusted_writers(Place::Image, &downloads).unwrap_err();
        let folder_err = ensure_only_trusted_writers(Place::Folder, &downloads).unwrap_err();
        assert!(image_err.to_string().contains(OWNER), "{image_err}");
        assert!(folder_err.to_string().contains(OWNER), "{folder_err}");

        let admin_owned_user_writable = owned_by(
            ADMINISTRATORS,
            vec![
                grant(SYSTEM, FULL_CONTROL),
                grant(ADMINISTRATORS, FULL_CONTROL),
                grant(OWNER, FULL_CONTROL),
            ],
        );
        let grant_err =
            ensure_only_trusted_writers(Place::Folder, &admin_owned_user_writable).unwrap_err();
        assert!(grant_err.to_string().contains(OWNER), "{grant_err}");
    }

    #[test]
    fn refuses_an_object_another_account_owns() {
        let theirs = owned_by(OTHER_USER, vec![grant(ADMINISTRATORS, FULL_CONTROL)]);

        assert!(!allows(Place::Image, &theirs));
        assert!(!allows(Place::Above, &theirs));
    }

    #[test]
    fn refuses_an_object_without_an_access_list() {
        let open = Security {
            owner: ADMINISTRATORS.to_string(),
            grants: None,
        };

        assert!(!allows(Place::Above, &open));
    }

    #[test]
    fn refuses_a_folder_where_another_account_may_plant_a_dll() {
        let folder = owned_by(
            ADMINISTRATORS,
            vec![grant(ADMINISTRATORS, FULL_CONTROL), grant(USERS, ADD_FILE)],
        );

        assert!(!allows(Place::Folder, &folder));
        assert!(allows(Place::Above, &folder));
    }

    #[test]
    fn refuses_a_folder_above_that_another_account_may_rename_or_empty() {
        let renamable = owned_by(ADMINISTRATORS, vec![grant(EVERYONE, MODIFY)]);
        let emptiable = owned_by(ADMINISTRATORS, vec![grant(USERS, DELETE_CHILD)]);
        let open = owned_by(ADMINISTRATORS, vec![grant(EVERYONE, GENERIC_ALL)]);

        assert!(!allows(Place::Above, &renamable));
        assert!(!allows(Place::Above, &emptiable));
        assert!(!allows(Place::Above, &open));
    }

    #[test]
    fn refuses_generic_write_on_the_helper() {
        let writable = owned_by(ADMINISTRATORS, vec![grant(USERS, GENERIC_WRITE)]);

        assert!(!allows(Place::Image, &writable));
    }

    #[test]
    fn ignores_entries_that_reach_only_new_children() {
        let folder = owned_by(
            ADMINISTRATORS,
            vec![
                grant(ADMINISTRATORS, FULL_CONTROL),
                for_children(AUTHENTICATED_USERS, MODIFY),
                for_children(CREATOR_OWNER, GENERIC_ALL),
            ],
        );

        assert!(allows(Place::Folder, &folder));
    }

    #[test]
    fn compares_sids_without_regard_to_case() {
        let installed = owned_by("s-1-5-32-544", vec![grant("s-1-5-18", FULL_CONTROL)]);

        assert!(allows(Place::Image, &installed));
    }

    #[test]
    fn walks_from_the_helper_up_to_the_root() {
        let walked: Vec<(Place, &Path)> =
            places(Path::new("/opt/myntra/MyntraHelperService")).collect();

        assert_eq!(
            walked,
            vec![
                (Place::Image, Path::new("/opt/myntra/MyntraHelperService")),
                (Place::Folder, Path::new("/opt/myntra")),
                (Place::Above, Path::new("/opt")),
                (Place::Above, Path::new("/")),
            ],
        );
    }

    #[test]
    fn walks_from_an_install_folder_up_to_the_root() {
        let walked: Vec<(Place, &Path)> = dir_places(Path::new("/opt/myntra")).collect();

        assert_eq!(
            walked,
            vec![
                (Place::Folder, Path::new("/opt/myntra")),
                (Place::Above, Path::new("/opt")),
                (Place::Above, Path::new("/")),
            ],
        );
    }
}
