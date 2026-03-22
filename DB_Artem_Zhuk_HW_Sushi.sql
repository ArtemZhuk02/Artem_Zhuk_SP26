-- MySQL Workbench Forward Engineering

SET @OLD_UNIQUE_CHECKS=@@UNIQUE_CHECKS, UNIQUE_CHECKS=0;
SET @OLD_FOREIGN_KEY_CHECKS=@@FOREIGN_KEY_CHECKS, FOREIGN_KEY_CHECKS=0;
SET @OLD_SQL_MODE=@@SQL_MODE, SQL_MODE='ONLY_FULL_GROUP_BY,STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION';

-- -----------------------------------------------------
-- Schema mydb
-- -----------------------------------------------------
-- Why 3NF?
-- To avoid data duplication and keep the database clean.

-- -----------------------------------------------------
-- Schema mydb
--
-- Why 3NF?
-- To avoid data duplication and keep the database clean.
-- -----------------------------------------------------
CREATE SCHEMA IF NOT EXISTS `mydb` DEFAULT CHARACTER SET utf8 ;
USE `mydb` ;

-- -----------------------------------------------------
-- Table `mydb`.`districts`
-- -----------------------------------------------------
CREATE TABLE IF NOT EXISTS `mydb`.`districts` (
  `d_district_id` INT UNSIGNED NOT NULL AUTO_INCREMENT,
  `d_name` VARCHAR(100) NOT NULL,
  PRIMARY KEY (`d_district_id`),
  UNIQUE INDEX `d_name_UNIQUE` (`d_name` ASC) VISIBLE)
ENGINE = InnoDB
DEFAULT CHARACTER SET = utf8;


-- -----------------------------------------------------
-- Table `mydb`.`addresses`
-- -----------------------------------------------------
CREATE TABLE IF NOT EXISTS `mydb`.`addresses` (
  `adr_address_id` INT UNSIGNED NOT NULL AUTO_INCREMENT,
  `adr_street` VARCHAR(255) NOT NULL,
  `adr_house_number` VARCHAR(10) NOT NULL,
  `adr_apartment` VARCHAR(10) NULL,
  `adr_district_id` INT UNSIGNED NOT NULL,
  PRIMARY KEY (`adr_address_id`),
  INDEX `fk_addresses_districts_idx` (`adr_district_id` ASC) VISIBLE,
  CONSTRAINT `fk_addresses_districts`
    FOREIGN KEY (`adr_district_id`)
    REFERENCES `mydb`.`districts` (`d_district_id`)
    ON DELETE NO ACTION
    ON UPDATE NO ACTION)
ENGINE = InnoDB
DEFAULT CHARACTER SET = utf8;


-- -----------------------------------------------------
-- Table `mydb`.`customers`
-- -----------------------------------------------------
CREATE TABLE IF NOT EXISTS `mydb`.`customers` (
  `cu_customer_id` INT UNSIGNED NOT NULL AUTO_INCREMENT,
  `cu_first_name` VARCHAR(50) NOT NULL,
  `cu_last_name` VARCHAR(50) NOT NULL,
  `cu_phone` VARCHAR(20) NOT NULL,
  `сu_email` VARCHAR(100) NOT NULL,
  PRIMARY KEY (`cu_customer_id`),
  UNIQUE INDEX `с_email_UNIQUE` (`сu_email` ASC) VISIBLE,
  UNIQUE INDEX `cu_phone_UNIQUE` (`cu_phone` ASC) VISIBLE)
ENGINE = InnoDB
DEFAULT CHARACTER SET = utf8;


-- -----------------------------------------------------
-- Table `mydb`.`categories`
-- -----------------------------------------------------
CREATE TABLE IF NOT EXISTS `mydb`.`categories` (
  `ca_category_id` INT UNSIGNED NOT NULL AUTO_INCREMENT,
  `ca_name` VARCHAR(50) NOT NULL,
  PRIMARY KEY (`ca_category_id`),
  UNIQUE INDEX `ca_name_UNIQUE` (`ca_name` ASC) VISIBLE)
ENGINE = InnoDB
DEFAULT CHARACTER SET = utf8;


-- -----------------------------------------------------
-- Table `mydb`.`products`
-- -----------------------------------------------------
CREATE TABLE IF NOT EXISTS `mydb`.`products` (
  `p_product_id` INT UNSIGNED NOT NULL AUTO_INCREMENT,
  `p_name` VARCHAR(150) NOT NULL,
  `p_description` TEXT NULL,
  `p_weight_gram` INT UNSIGNED NOT NULL,
  `p_category_id` INT UNSIGNED NOT NULL,
  PRIMARY KEY (`p_product_id`),
  UNIQUE INDEX `p_name_UNIQUE` (`p_name` ASC) VISIBLE,
  INDEX `fk_products_categories1_idx` (`p_category_id` ASC) VISIBLE,
  UNIQUE INDEX `p_weight_gram_UNIQUE` (`p_weight_gram` ASC) VISIBLE,
  CONSTRAINT `fk_products_categories1`
    FOREIGN KEY (`p_category_id`)
    REFERENCES `mydb`.`categories` (`ca_category_id`)
    ON DELETE NO ACTION
    ON UPDATE NO ACTION)
ENGINE = InnoDB
DEFAULT CHARACTER SET = utf8;


-- -----------------------------------------------------
-- Table `mydb`.`price_history`
-- -----------------------------------------------------
CREATE TABLE IF NOT EXISTS `mydb`.`price_history` (
  `ph_price_id` INT UNSIGNED NOT NULL AUTO_INCREMENT,
  `ph_price` DECIMAL(10,2) UNSIGNED NOT NULL,
  `ph_valid_from` DATETIME NOT NULL,
  `ph_product_id` INT UNSIGNED NOT NULL,
  PRIMARY KEY (`ph_price_id`),
  INDEX `fk_price_history_products1_idx` (`ph_product_id` ASC) VISIBLE,
  CONSTRAINT `fk_price_history_products1`
    FOREIGN KEY (`ph_product_id`)
    REFERENCES `mydb`.`products` (`p_product_id`)
    ON DELETE NO ACTION
    ON UPDATE NO ACTION)
ENGINE = InnoDB
DEFAULT CHARACTER SET = utf8
COMMENT = 'Table logic: Stores all price changes for products over time.';


-- -----------------------------------------------------
-- Table `mydb`.`courier_types`
-- -----------------------------------------------------
CREATE TABLE IF NOT EXISTS `mydb`.`courier_types` (
  `ct_type_id` INT UNSIGNED NOT NULL AUTO_INCREMENT,
  `ct_name` VARCHAR(50) NOT NULL,
  PRIMARY KEY (`ct_type_id`),
  UNIQUE INDEX `ct_name_UNIQUE` (`ct_name` ASC) VISIBLE)
ENGINE = InnoDB
DEFAULT CHARACTER SET = utf8;


-- -----------------------------------------------------
-- Table `mydb`.`couriers`
-- -----------------------------------------------------
CREATE TABLE IF NOT EXISTS `mydb`.`couriers` (
  `cour_courier_id` INT UNSIGNED NOT NULL AUTO_INCREMENT,
  `cour_full_name` VARCHAR(100) NOT NULL,
  `cour_phone` VARCHAR(20) NOT NULL,
  `cour_is_active` TINYINT(1) NOT NULL,
  `cour_type_id` INT UNSIGNED NOT NULL,
  `cour_manager_id` INT UNSIGNED NULL,
  PRIMARY KEY (`cour_courier_id`),
  UNIQUE INDEX `cour_phone_UNIQUE` (`cour_phone` ASC) VISIBLE,
  INDEX `fk_couriers_courier_types1_idx` (`cour_type_id` ASC) VISIBLE,
  INDEX `fk_couriers_couriers1_idx` (`cour_manager_id` ASC) VISIBLE,
  CONSTRAINT `fk_couriers_courier_types1`
    FOREIGN KEY (`cour_type_id`)
    REFERENCES `mydb`.`courier_types` (`ct_type_id`)
    ON DELETE NO ACTION
    ON UPDATE NO ACTION,
  CONSTRAINT `fk_couriers_couriers1`
    FOREIGN KEY (`cour_manager_id`)
    REFERENCES `mydb`.`couriers` (`cour_courier_id`)
    ON DELETE SET NULL
    ON UPDATE CASCADE)
ENGINE = InnoDB
DEFAULT CHARACTER SET = utf8
COMMENT = 'self-connection\nColumn: cour_manager_id - Link to another courier who is a boss. Can be NULL for the top manager.\nConstraint: ON DELETE SET NULL - If a manager leaves, workers just stay without a boss, not deleted.';


-- -----------------------------------------------------
-- Table `mydb`.`order_statuses`
-- -----------------------------------------------------
CREATE TABLE IF NOT EXISTS `mydb`.`order_statuses` (
  `os_status_id` INT UNSIGNED NOT NULL AUTO_INCREMENT,
  `os_status_name` VARCHAR(50) NOT NULL,
  PRIMARY KEY (`os_status_id`),
  UNIQUE INDEX `os_status_name_UNIQUE` (`os_status_name` ASC) VISIBLE)
ENGINE = InnoDB
DEFAULT CHARACTER SET = utf8;


-- -----------------------------------------------------
-- Table `mydb`.`orders`
-- -----------------------------------------------------
CREATE TABLE IF NOT EXISTS `mydb`.`orders` (
  `o_order_id` INT UNSIGNED NOT NULL AUTO_INCREMENT,
  `o_created_at` DATETIME NOT NULL,
  `o_total_price` DECIMAL(10,2) UNSIGNED NOT NULL,
  `o_address_id` INT UNSIGNED NOT NULL,
  `o_customer_id` INT UNSIGNED NOT NULL,
  `o_status_id` INT UNSIGNED NOT NULL,
  PRIMARY KEY (`o_order_id`),
  INDEX `fk_orders_addresses1_idx` (`o_address_id` ASC) VISIBLE,
  INDEX `fk_orders_customers1_idx` (`o_customer_id` ASC) VISIBLE,
  INDEX `fk_orders_order_statuses1_idx` (`o_status_id` ASC) VISIBLE,
  CONSTRAINT `fk_orders_addresses1`
    FOREIGN KEY (`o_address_id`)
    REFERENCES `mydb`.`addresses` (`adr_address_id`)
    ON DELETE RESTRICT
    ON UPDATE CASCADE,
  CONSTRAINT `fk_orders_customers1`
    FOREIGN KEY (`o_customer_id`)
    REFERENCES `mydb`.`customers` (`cu_customer_id`)
    ON DELETE RESTRICT
    ON UPDATE CASCADE,
  CONSTRAINT `fk_orders_order_statuses1`
    FOREIGN KEY (`o_status_id`)
    REFERENCES `mydb`.`order_statuses` (`os_status_id`)
    ON DELETE RESTRICT
    ON UPDATE CASCADE)
ENGINE = InnoDB
DEFAULT CHARACTER SET = utf8
COMMENT = 'Constraint: \n - ON DELETE RESTRICT - We cannot delete a customer if they have orders. History is protected.\n - ON UPDATE CASCADE - If ID changes, it updates everywhere automatically.';


-- -----------------------------------------------------
-- Table `mydb`.`order_items`
-- -----------------------------------------------------
CREATE TABLE IF NOT EXISTS `mydb`.`order_items` (
  `oi_order_item_id` INT UNSIGNED NOT NULL AUTO_INCREMENT,
  `oi_quantity` INT UNSIGNED NOT NULL,
  `oi_price_at_time` DECIMAL(10,2) UNSIGNED NOT NULL,
  `oi_order_id` INT UNSIGNED NOT NULL,
  `oi_product_id` INT UNSIGNED NOT NULL,
  PRIMARY KEY (`oi_order_item_id`),
  INDEX `fk_order_items_orders1_idx` (`oi_order_id` ASC) VISIBLE,
  INDEX `fk_order_items_products1_idx` (`oi_product_id` ASC) VISIBLE,
  CONSTRAINT `fk_order_items_orders1`
    FOREIGN KEY (`oi_order_id`)
    REFERENCES `mydb`.`orders` (`o_order_id`)
    ON DELETE RESTRICT
    ON UPDATE CASCADE,
  CONSTRAINT `fk_order_items_products1`
    FOREIGN KEY (`oi_product_id`)
    REFERENCES `mydb`.`products` (`p_product_id`)
    ON DELETE RESTRICT
    ON UPDATE CASCADE)
ENGINE = InnoDB
DEFAULT CHARACTER SET = utf8
COMMENT = 'It is my connection between orders and products.\nM-M\noi_price_at_time - Saves the price of the product on the day of buying\noi_quantity - Number of items in one order.';


-- -----------------------------------------------------
-- Table `mydb`.`deliveries`
-- -----------------------------------------------------
CREATE TABLE IF NOT EXISTS `mydb`.`deliveries` (
  `del_delivery_id` INT UNSIGNED NOT NULL AUTO_INCREMENT,
  `del_estimated_time` DATETIME NOT NULL,
  `del_actual_time` DATETIME NULL,
  `del_order_id` INT UNSIGNED NOT NULL,
  `del_courier_id` INT UNSIGNED NOT NULL,
  PRIMARY KEY (`del_delivery_id`),
  INDEX `fk_deliveries_orders1_idx` (`del_order_id` ASC) VISIBLE,
  INDEX `fk_deliveries_couriers1_idx` (`del_courier_id` ASC) VISIBLE,
  CONSTRAINT `fk_deliveries_orders1`
    FOREIGN KEY (`del_order_id`)
    REFERENCES `mydb`.`orders` (`o_order_id`)
    ON DELETE RESTRICT
    ON UPDATE CASCADE,
  CONSTRAINT `fk_deliveries_couriers1`
    FOREIGN KEY (`del_courier_id`)
    REFERENCES `mydb`.`couriers` (`cour_courier_id`)
    ON DELETE RESTRICT
    ON UPDATE CASCADE)
ENGINE = InnoDB
DEFAULT CHARACTER SET = utf8;


SET SQL_MODE=@OLD_SQL_MODE;
SET FOREIGN_KEY_CHECKS=@OLD_FOREIGN_KEY_CHECKS;
SET UNIQUE_CHECKS=@OLD_UNIQUE_CHECKS;
