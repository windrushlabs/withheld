import "@hotwired/turbo"
import { Application } from "@hotwired/stimulus"
import DialogController from "withheld/controllers/dialog_controller"
import FlashController from "withheld/controllers/flash_controller"
import RefreshController from "withheld/controllers/refresh_controller"
import ReviewController from "withheld/controllers/review_controller"

const application = Application.start()
application.debug = false

application.register("wh-dialog", DialogController)
application.register("wh-flash", FlashController)
application.register("wh-refresh", RefreshController)
application.register("wh-review", ReviewController)
