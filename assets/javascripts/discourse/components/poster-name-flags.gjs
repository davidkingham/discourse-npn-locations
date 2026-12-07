import Component from "@glimmer/component";
import LocationFlags from "./location-flags";

// Renders the poster's country and region flags inside the post header's
// name row (after the name and user title), so name, title, flags, and any
// badge a theme adds after `.names` all sit on one line.
export default class PosterNameFlags extends Component {
  get post() {
    return this.args.outletArgs?.post ?? this.args.post;
  }

  get geoLocation() {
    return this.post?.user_custom_fields?.geo_location || null;
  }

  <template><LocationFlags @geoLocation={{this.geoLocation}} /></template>
}
